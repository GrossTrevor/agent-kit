# core-enable-personal: plan

Stage S7 of the campaign core-0-4-0 (piece g: C-13, with F-5; shipping in 0.6.0). One unattended Hawthorne run of at
most 8 h, Sunday night, from main after S6 (core-hawthorne-fold) merges, covering this spec and then release-0-6-0,
which comes last in the night.
Inputs: requirements.md (R1-R14, milestones M1-M2), design.md, tasks.md (T1-T8), decisions.md (D-1, decided A: the user
adds `ADDED_060=(PROJECT_NOTES_FILE NOTES_IN_AGENTS)` to three locked tests before S7's prep), campaign.md (S7's exit
criteria, Scope limits, Delegation) and `moab journal core-0-4-0`. The code was read on main at `060f3d2` (0.5.0, S6
not merged yet); every line reference below is from there, and the lead re-reads the ones in shared files after S6
merges (Needs attention 2).

## Open questions

None that block S7. One brief, written for the lead to file (this plan was made in a linked worktree), is listed in
Needs attention 4 and can take its default (A, the spec as written) tonight:
- `docs/proposals/core-enable-personal-plan-questions.md`: D-2 (the id kit-status should assign), "After a core sync,
  should a gitdir repo whose hook is an older core render still FAIL health?" [blocks: nothing in S7].

**Settled by the spec, the code, a decision or a precedent (noted so nobody asks again):**
- *Folded ids (core-config-trust D-1 A; core-pipeline-places and core-status-people did the same).* tasks.md's
  test-only T1, T3, T5 and T7 are the test-writer steps of T2, T4, T6 and T8, with the same files. Each id gets a
  `test(Tn)` commit, then a `feat(Tn)`. The Task index lists T2, T4, T6 and T8.
- *Where the core's hook goes, and which hook runs (a correction to design §2 and R6, within the Assumptions' intent).*
  `git rev-parse --git-path hooks` honours `core.hooksPath`: in this repo's linked worktree it prints
  `<main checkout>/.githooks` (the repo's own hooks path), while `--git-common-dir` prints `<main checkout>/.git`.
  So design §2's `<git-path hooks>` would put `<KIT_NAME>-pre-commit` in the hooks-path directory, often inside the
  worktree (`.githooks/`, `.husky/`), which R6 forbids. The plan uses two names:
  - **G**, where the core writes: `$(git -C <repo> rev-parse --path-format=absolute --git-common-dir)/hooks`. It is the
    common directory's, so linked worktrees run it too (the Assumptions' first bullet). `mkdir -p` it if missing.
  - **E**, the hook that runs: `$(git -C <repo> rev-parse --path-format=absolute --git-path hooks)/pre-commit`, git's own
    resolution of `core.hooksPath` (else `G/pre-commit`). Health (R8) reads E, so it needn't resolve a relative
    hooks path itself.
  - **R6's line** (the Assumptions let the planner change its wording) is exactly
    `"$(git rev-parse --path-format=absolute --git-common-dir)/hooks/<KIT_NAME>-pre-commit" || exit 1`, built in one
    place in each of enable and health from the same format string, and compared with `grep -qxF`. A missing file
    makes the line exit 1, so a commit fails closed. `--path-format` needs git 2.31; the campaign's floor is 2.43.
- *gitdir, decided per repo, in the check phase (design §2's "every check before the first write"):*
  1. E byte-identical to the rendered hook: kept ("already there, left alone"), nothing written, no step;
  2. `core.hooksPath` unset (any scope, as `git config --get` reads it) and nothing at `G/pre-commit` (file or link):
     write the rendered hook there, mode 755; "created" names it as in the git directory;
  3. otherwise: `G/<KIT_NAME>-pre-commit` that exists and differs from the render refuses, exit 1, before any write.
     Missing, write it (755). Then, unless E already holds R6's line, print the step. When E doesn't exist (a hooks
     path with no `pre-commit`), the step says to create E with `#!/bin/sh` first and mode 755. Enable never writes E.
  Case 1 and "E holds R6's line" make a second run change nothing and print no step, as the locked
  `tests/test-enable.sh`'s second-run property asks of the defaults.
- *The step (R6, CORE-RULES "Copy-ready steps").* Built with `lib/steps.sh` (`steps_reset`, `steps_step`,
  `steps_body text`, `steps_end`): one step per repo, "**Step n — Run the core's pre-commit check from <E>**", a
  sentence saying to add the line before any `exit` in E (or create E), then the line alone in a `text` fence. It is a
  by-hand edit, not a command, so no `bash` fence and no action script. It must pass `steps_lint --generated`. It
  comes after the created, kept and notes lists and before the "nothing is committed" line.
- *R7's scope.* "Never moved, overwritten, chmodded or deleted" holds in both modes. "No file outside the git
  directory, the root's `ENABLE_FILES` and `info/exclude` changes" is for `gitdir` (`hookspath` writes `.githooks/` and
  the config, as 0.5.0). The first `REPO_CONFIG` file, where enable appends `BASE_BRANCH` when there's no main, master
  or origin/HEAD (`tools/kit-enable.sh:132-145`), counts with `ENABLE_FILES`, as today.
- *A bad value at enable time.* `ENABLE_CORE_FILES` or `ENABLE_PRECOMMIT` outside its two values makes enable refuse
  (exit 1, nothing written), as well as failing health (R1, R5). It only tightens.
- *R2's skip* compares an item's template, after `@CORE@` is filled in (`lib/adapter.sh:128`), with
  `$CORE_HOME/templates/repo/AGENTS.md` and `…/CLAUDE.md`. A kit item that names the core's own template is skipped
  with `off` too. A kit item for `AGENTS.md` with its own template is written. The `@AGENTS.md` note
  (`tools/kit-enable.sh:118-120`) isn't printed with `off`. The marker check (`:93-94`) is unchanged.
- *Staging (R9, design §3).* `git -C <root> check-ignore -q --no-index -- ./<path>`, never with
  `GIT_LITERAL_PATHSPECS` (git 2.53 refuses it with check-ignore; journal S5). Exit 0 drops the path from `to_stage`
  and lists it under "created (not staged: ignored)". Exit 1 keeps it. Any other exit keeps it, so `git add` fails and
  prints today's note: the error path is 0.5.0's.
- *Health (R8, design §4).*
  - The FAIL uses the check name `pre-commit`, not `adapter`: `tools/kit-install.sh:68-70` refuses an install on any
    `FAIL adapter` line, and a repo not yet wired in mustn't stop a kit's install. The three value checks are `adapter`
    lines, next to `CHECK_WORKSPACE_REPOS`' (`bin/kit-info:370`).
  - Repos: `kc_find_root "$PWD"`, then `kc_main` and `kc_repos`, as `health_stamp_trusted` does (`bin/kit-info:323-339`).
    Outside a kit root, nothing.
  - The FAIL line names the repo and E. Each failing repo's step (the same text enable prints) comes after every check
    line, so the line readers (`lib/moab/stage.sh:242-244`, `tools/sync-core.sh:43`) see only check lines.
  - Two WARNs, which only add: E holds R6's line but `G/<KIT_NAME>-pre-commit` is missing or not executable (every
    commit would fail), or differs from the current render (an older core's check).
  - The rendered hook is built as `tools/kit-enable.sh:106-111` builds it (`kit-info render` on
    `templates/repo/pre-commit`, then `__CONFIG_ENV_FILES__`). It's a few duplicated lines, not a new `lib/` file:
    README's Layout lists every `lib/` file, and README isn't in the spec's change list. T6's test pins that the two
    agree by running enable and then health on the same scratch repos.
- *The notes file's lines (design §5 asks the planner to list them).* In `skills/onboard/SKILL.md`: `:3` (the
  description's "write AGENTS.md"), `:24` (the heading), `:25` (its first sentence), `:35` (the `@AGENTS.md` line,
  prefixed `{{?NOTES_IN_AGENTS}}`) and `:81` ("under "Never" in AGENTS.md"). `skills/spec/SKILL.md:51` and
  `agents/implementer.md:10`. Line 19 (the files onboard reads) stays: it lists files to read, not the facts file.
- *Mock values (R10's scratch-copy clause).* Any other value would change a locked result: `off` or `gitdir` changes
  what `tests/test-enable.sh` (it builds kits from both mocks) sees, and another notes file changes
  `tests/fixtures/render-0.4.0.sha256`. So the web mock gets all three at their defaults, written out
  (`ENABLE_CORE_FILES=on`, `ENABLE_PRECOMMIT=hookspath`, `PROJECT_NOTES_FILE=AGENTS.md`), as S5 wrote out
  `USER_LABEL=user`. The workspace mock gets none. Tests append the other values in scratch copies (the last line wins
  for an `s` key).
- *Help text.* `tools/kit-enable.sh`'s header is its `--help` (an awk read, no pinned range), so T4 updates it for the
  two modes. `bin/kit-info`'s header (`3,28`, pinned by AGENTS.md and `tests/test-slots-kit-info.sh:385-387`) doesn't
  change. If T6 must change it, the line count stays the same.
- *Production actions:* none. Nothing is deployed, migrated or published. Enable runs only on scratch repos.

## Needs attention

1. **D-1 A's locked edit must be on S7's base before prep.** On `060f3d2` the three files still hold only `ADDED_050`
   (`tests/test-pipeline.sh:87,92`, `test-pipeline-ship.sh:399,408`, `test-pipeline-agents.sh:390,399`). The user adds
   `ADDED_060=(PROJECT_NOTES_FILE NOTES_IN_AGENTS)` to each list and its forward check at the check-in, after S6
   merges. At T8's start the lead checks with a captured `grep -c ADDED_060` on the three files (each must give 2). If
   any gives less, T8 parks (Delegation: a locked-test edit is the user's), T2-T6 and the release still run, and the
   release notes say R4 didn't ship.
2. **This spec depends on S6 as merged.** S6 changes the same shared files first: `lib/adapter.sh` (`RUN_FOLD_FIXUPS`),
   `bin/kit-info` (`FOLD_FIXUPS` in `is_derived` and `render_value`, a health line), ADAPTER.md, MIGRATION.md's
   `(0.6.0)` rows, both fixtures, both mocks, AGENTS.md (the `hawthorne` range) and its own `release-notes.md`. So:
   - T2's rows, fixture lines, mock lines and derived name go after S6's, and its line numbers are re-read on the base;
   - `tests/fixtures/render-0.4.0.sha256` is "as S6 left it", and S6's new tests (`tests/test-kit-info-fold.sh`,
     `test-contract-fold.sh`, `test-hawthorne-fold.sh`, `test-hawthorne-fold-report.sh`) are locked by S7 and are in the
     before-committing lists below;
   - nothing here reads `hawthorne fold` or `RUN_FOLD_FIXUPS`. If S6 doesn't merge, S7 doesn't start (campaign
     "Depends on").
3. **Spec corrections, made in Settled, for the reviewer to check:** design §2's `<git-path hooks>` follows
   `core.hooksPath` (so G and E above); a second gitdir run must be idempotent (design has no case for E already being
   the core's hook); health's FAIL can't be an `adapter` line. The reviewer reads these against R6-R8.
4. **D-2 (unfiled, `docs/proposals/core-enable-personal-plan-questions.md`):** after a sync that changes
   `templates/repo/pre-commit`, every gitdir repo whose hook is the old render FAILs health until the user deletes it and
   re-runs enable. The plan builds A (as written), and T2's ADAPTER.md text gives that by-hand refresh. The lead files
   the brief with `kit-status decision add core-enable-personal --file …`.
5. **Found while planning, outside the spec, left as it is:**
   - with the default `hookspath`, enable sets `core.hooksPath` even when `.git/hooks/pre-commit` exists, so that hook
     stops running without a word (0.5.0's behaviour, which R5 keeps). A candidate for a later release;
   - `rules/WORKFLOW-RULES.md:3,21` and `skills/moab/SKILL.md:111` still say AGENTS.md holds project facts. R4 names only
     three files;
   - the rendered hook's second line says it is enabled through the hooks path (`templates/repo/pre-commit:2`), which
     is wrong for a gitdir copy. The template is frozen here (the same hook in either place);
   - `decisions.md` holds D-1 twice: the decided entry, then the original brief again with no status. The lead checks
     it with `kit-status --check core-enable-personal`; nobody edits the file by hand.
6. **e2e: no e2e task.** `kit-info slots e2e` gives the kit's Playwright slot (`npx playwright test`), which is for UI
   and HTTP journeys. This spec changes a command-line tool, health and templates. Each test drives `$CORE/tools/*` and
   `$CORE/bin/*` end to end on scratch repos and workspaces.
7. **Two `agent-verify` runs in one checkout wipe each other's logs** (journal, S3). Nobody starts a second one in the
   main checkout during the run.

## How the plan is built

- **One package.** `agent-verify paths` shows one root and no `package.json`. `fast` is `tests/run.sh`: every
  `tests/test-*.sh` in parallel (D-5 A), then shellcheck 0.11. Allow about 5-6 min.
- **Verify lines.** Each task's verify is its own test file, then `agent-verify fast`, once. `- verify:` sits straight
  under each `### Tn` heading (journal: Hawthorne's plan reader). No task runs `full`. The lead runs
  `agent-verify full` on the ship branch after T8, in the background, while the reviewer reads.
- **Tests first, inside each id.** The test-writer writes only the files under *tests* and commits them as
  `test(Tn): …`. The implementer writes only the files under *code* and commits them as `feat(Tn): …`. A wrong test goes
  back to the test-writer as a new file: once committed, a test is locked (journal S5: never `git reset`).
- **Order: T2, T4, T6, T8, serial.** T2 and T6 share `bin/kit-info`. T6's test runs T4's enable. T2 and T8 share
  `release-notes.md`. Hawthorne runs one foreground task at a time, in index order. T8 needs only T2 and the user's
  locked edit, so the lead may run it before T6 if T4 parks.
- **Frozen here:**
  - every existing `tests/test-*.sh`, `tests/lib.sh`, `tests/run.sh`, `tests/install-fixtures.sh`,
    `tests/stub-claude.sh`, every existing fixture line apart from T2's additions, and every existing mock line;
  - `tools/kit-install.sh`, `lib/install/` (the installer), `templates/repo/` (the hook's checks: the same rendered hook
    goes in either place), `hooks/`, `lib/kit-common.sh`, `lib/kit-rules.sh`, `lib/common.sh`, `lib/steps.sh` (sourced,
    not changed), `lib/hawthorne/`, `lib/moab/`, `lib/status/`, `lib/verify/`, `bin/agent-verify`, `rules/`, README.md
    and AGENTS.md.

  A task that needs anything else stops and reports it.
- **Rules for every task (R13, as core-config-trust R27-R29, plus the journal's lessons):**
  - A new test file is mode 100755 (`git ls-files -s`) and `shellcheck -x -S style` clean (0.11) from the repo root
    before its first commit. It holds no run of twelve digits: write `touch -d @<epoch>`.
  - Tests source `tests/lib.sh` and call the core by path. Enable runs only as `<kit>/core/tools/kit-enable.sh <dir>` on
    a kit built under `$WORK` the way `tests/install-fixtures.sh`'s `if_kit` builds one (as `tests/test-enable.sh` does),
    under `tests/lib.sh`'s `HOME`, with `GIT_CEILING_DIRECTORIES="$WORK"`, stdin from `/dev/null`, and scratch repos and
    workspaces under `$WORK` only. Both mocks. Aim for under a minute per file. Never run `tools/kit-install.sh`.
  - **Never put the text `core.hooksPath` on a command line or in a commit message:** the run's forbidden list refuses
    it anywhere on the line (`lib/hawthorne/policy.sh:62`), and `git config` at a command position too (`:61`). Write it
    only with the file tools; commit subjects say "hooks path". A commit message never holds the letters "-n" as an
    option (journal S2b).
  - In the agents' own commands, a scratch repo's branch is never `main` (journal S1). Inside a test file it may be.
  - The test-writer checks its cases against a throwaway reference in `$TMPDIR`, built with `cp -R` and the file tools,
    one plain command per call (journal S1). The lead copies the reference patch to `.agent/tmp/` for the implementer.
  - Pin only what you depend on. Never pin `KA_KEYS`' length, a `--help` range, line counts or the whole health output.
  - A test that reads `docs/specs/` skips without `$CORE/docs/specs`, printing `# SKIP` (R12).
  - Capture first, then grep; never `cmd | grep -q` under `pipefail`. Never `while … done < <(cmd)` where an empty
    result would mean "allow" (AGENTS.md Traps).
  - Synthetic data only. No test, fixture or commit message names a deploy command, an env file in a command line,
    git's hook-skipping flag or one of the user's Moab commands. Commit named paths only, never `-A`.

## Tasks

### T2: The interface: three keys, a derived name, value checks, docs, fixtures, the web mock, release notes (tasks.md T1 + T2)
- verify: `bash tests/test-kit-info-enable-personal.sh && agent-verify fast`
- goal: register `ENABLE_CORE_FILES`, `ENABLE_PRECOMMIT` and `PROJECT_NOTES_FILE` at 0.5.0's behaviour, add
  `NOTES_IN_AGENTS`, FAIL health on a bad value of each, and document them
- requirements: R1 (key and health), R3, R5 (key and health), R10, R11 (the derived name), R12, R13, R14
- size: M (about 175 lines: a test of about 110; 3 `KA_KEYS` rows; 2 derived-name lines; about 8 health lines; about 25
  ADAPTER.md lines; 3 MIGRATION.md rows; 6 fixture lines; 3 mock lines; about 15 release-note lines)
- milestones: M2
- owns:
  - tests (test-writer): `tests/test-kit-info-enable-personal.sh` (new). The cases:
    - with no adapter, `kit-info get` and `--json` give `on`, `hookspath` and `AGENTS.md`;
    - the web mock reads back the three defaults from the adapter (Settled); scratch copies with `off`, `gitdir` and
      `CLAUDE.local.md` appended read those back;
    - health FAILs (an `adapter` line) for `ENABLE_CORE_FILES=yes`, `ENABLE_PRECOMMIT=core`, and `PROJECT_NOTES_FILE`
      empty (written out), `/abs/notes.md`, `..`, `../x.md`, `docs/../x.md` and `docs/..`; no FAIL for `off`, `gitdir`,
      `AGENTS.md`, `CLAUDE.local.md`, `docs/NOTES.md` or `..notes.md` (a segment that only starts with dots);
    - both mocks as committed are health-clean (no new FAIL or WARN line);
    - `kit-info render` of a scratch template with a `{{?NOTES_IN_AGENTS}}` line and a `{{!NOTES_IN_AGENTS}}` line
      keeps the first only with the default, and the second only with `CLAUDE.local.md`; `{{PROJECT_NOTES_FILE}}`
      renders the value; an adapter line `NOTES_IN_AGENTS=yes` is an unknown key (health WARN);
    - MIGRATION.md's `## New adapter keys` has the three rows with `(0.6.0)` and the defaults `on`, `hookspath` and
      `AGENTS.md`;
    - ADAPTER.md's "Install, tools and enable" names the three keys and both modes, says the gitdir hook isn't
      versioned or shared, gives R6's line, says health FAILs (as `pre-commit`) until the hook runs it, and how to move
      a repo from `hookspath` to `gitdir` by hand; its derived-names paragraph names `NOTES_IN_AGENTS`;
    - `docs/specs/core-enable-personal/release-notes.md` names the three keys, the derived name and the health check
      (only when `$CORE/docs/specs` exists, else `# SKIP`).
  - code (implementer):
    - `lib/adapter.sh`: design §5-§6's three rows, the two `ENABLE_*` keys after `ENABLE_EXCLUDES` and
      `PROJECT_NOTES_FILE` with them. No `KA_FUNCTIONS` change;
    - `bin/kit-info`: three value checks in `cmd_health`, next to `CHECK_WORKSPACE_REPOS`' (`:370`); `NOTES_IN_AGENTS`
      in `is_derived` and `render_value`, beside S6's `FOLD_FIXUPS`. Nothing else in the file;
    - `ADAPTER.md`: three rows in the enable table (after `ENABLE_EXCLUDES`, `:409`), the gitdir paragraph (R6's line, R8's FAIL, the
      by-hand moves: hookspath to gitdir, and the refresh after a sync, D-2 A), and `NOTES_IN_AGENTS` in the
      derived-names paragraph (`:262-266`). Any step it shows passes `steps_lint`;
    - `MIGRATION.md`: three `## New adapter keys` rows, each `(0.6.0)`, after S6's;
    - `tests/fixtures/kit-info-defaults.tsv` and `tests/fixtures/kit-info-full.tsv`: three lines each, at the `KA_KEYS`
      positions;
    - `tests/mocks/web/kit/adapter.conf`: the three defaults, appended (`git diff` shows three `+` lines);
    - `docs/specs/core-enable-personal/release-notes.md` (new): C-13's CHANGELOG lines for 0.6.0 (the three keys, both
      modes, the staging change, the health check), and a "Tests" line naming D-1 A's locked edit. T8 finishes it.
- deps: none (S6 merged into the base)
- before committing, these locked suites must pass unchanged:
  - `tests/test-kit-info.sh`, `test-migration.sh`, and every `tests/test-kit-info-*.sh` (`config-trust`,
    `pipeline-places`, `stamp-dir`, `stamp-trust`, `status-people`, `verify-kit`, and S6's `fold`);
  - `test-pipeline-keys.sh`, `test-install-keys.sh`, `test-verify-keys.sh`, `test-kit-hooks-keys.sh`,
    `test-steps-docs.sh` and `test-slots-kit-info.sh` (they read the fixtures, `KA_KEYS` and ADAPTER.md);
  - `test-install-mocks.sh`, `test-install.sh`, `test-install-check.sh`, `test-kit-hooks-health.sh` and
    `test-enable.sh` (it builds kits from the mocks);
  - every `tests/test-pipeline*.sh` (no template uses the names yet), `test-release-files.sh` and `test-clean.sh`.
- risk: medium. `lib/adapter.sh` is the shared interface, and the web mock feeds about 100 locked tests; a value that
  changes one of them is caught here.

### T4: Enable: the core's files, the hook in the git directory, staging (tasks.md T3 + T4)
- verify: `bash tests/test-enable-personal.sh && agent-verify fast`
- goal: with `ENABLE_CORE_FILES=off` enable skips the core's two items and the `@AGENTS.md` note; with
  `ENABLE_PRECOMMIT=gitdir` it writes the hook in the git directory or beside an existing one with a step, never
  touching a worktree file, the git config or an existing hook; it never stages an ignored path; the defaults are 0.5.0's
- requirements: R2, R6, R7, R9, R13, R14
- size: L (about 310 lines: a test of about 220; about 90 lines in `tools/kit-enable.sh`). It's kept whole because it's
  one file, the property (R7) runs over the starting states of all three changes, and C-13's extra review round takes
  them together. The code alone is under 100 lines.
- milestones: M2
- owns:
  - tests (test-writer): `tests/test-enable-personal.sh` (new), on kits built from both mocks with lines appended,
    scratch repos and a scratch workspace. The cases:
    - R2, `ENABLE_CORE_FILES=off`: no root AGENTS.md or CLAUDE.md, no `@AGENTS.md` note with a CLAUDE.md already there;
      a kit item for AGENTS.md with its own template is written; a kit item naming the core's own template is skipped;
      no marker item and no marker: exit 1, nothing written (no file, no config, nothing staged, no hook);
    - R6, gitdir, no hook and no hooks path: `G/pre-commit` exists, mode 755, byte-identical to what the default run puts
      in `.githooks/pre-commit`; `git status --porcelain` and `git config --local --list` unchanged; no `.githooks/`;
      "created" names it;
    - R6, gitdir, an existing `G/pre-commit`: its bytes, mode and inode unchanged; `G/<KIT_NAME>-pre-commit` is the
      rendered hook, 755; the output holds a step that passes `steps_lint --generated` and holds R6's line exactly
      (Settled) as a whole line;
    - R6, gitdir, the hooks path set to `.husky` with a `.husky/pre-commit` (and once with none): nothing under the
      worktree changes or appears, the config is unchanged, the core's hook is in G (not `.husky/`), and the step names
      `.husky/pre-commit` (and says to create it when it's missing);
    - a different `G/<KIT_NAME>-pre-commit` already there: exit 1, nothing written anywhere (the root's files, the
      hooks, `info/exclude`, the index);
    - a second gitdir run, after each case above and after R6's line is added to the hook: nothing changes and no step
      is printed (Settled);
    - in a linked worktree of an enabled repo, `git commit` runs the core's check: a staged synthetic env file is
      refused, as `tests/test-enable-templates.sh:196-205` does it, both when the check is `G/pre-commit` and when an
      existing hook runs it through R6's line;
    - a bad `ENABLE_CORE_FILES` or `ENABLE_PRECOMMIT` value: exit 1, nothing written;
    - [PROPERTY] R7, over seeded starting states (`G/pre-commit` absent, a file or a link; the hooks path unset,
      relative or absolute, with or without its hook; each mode; a seed variable as `tests/test-enable.sh` has):
      every existing hook keeps its bytes, mode, inode and mtime; in gitdir nothing outside the git directory, the
      root's `ENABLE_FILES` (and the `BASE_BRANCH` config file, Settled) and `info/exclude` changes, and the config
      is unchanged;
    - R9: a kit item whose destination an `ENABLE_EXCLUDES` line ignores is written, not staged, and listed as
      "created (not staged: ignored)"; the rest is staged; with the hooks path mode and `.githooks/` ignored by
      `.gitignore`, the hook isn't staged;
    - the defaults, both mocks: what is written, staged and configured, and the report, equal what the same run gives
      with the enable script as it is when T4 starts (the test-writer keeps that copy in the test's `$WORK`, from the
      reference, as `tests/test-enable.sh`'s `T14_ENABLE` allows); the locked `tests/test-enable.sh` passes.
  - code (implementer): `tools/kit-enable.sh` only:
    - the header (its `--help`) for the two modes;
    - the two values checked before anything else (Settled);
    - design §1 in the `ENABLE_FILES` loop (`:83-91`) and the note (`:118-120`);
    - the gitdir decisions in the check phase (Settled), after the hook render (`:106-111`); the hooks-path branch of
      the per-repo block (`:147-161`) as it is;
    - the staging filter before `:173-175`, and the "not staged: ignored" list;
    - the steps after the notes list, through `lib/steps.sh`.
- deps: T2
- before committing:
  - `tests/test-enable.sh`, `test-enable-templates.sh`, `test-kit-rules.sh` and `test-pipeline-isolation.sh` (all
    run kit-enable), every `tests/test-install*.sh`, `test-release-files.sh`, `test-steps-docs.sh` and `test-clean.sh`;
  - T2's new test.
- risk: high. It's the installer's enable (AGENTS.md: `tools/kit-enable.sh` is installer code), it decides where the
  secret and `.env` guard lives (F-5), and it writes into `.git`. A wrong G puts files in a team's worktree; a missed
  check-phase refusal leaves a half-enabled repo. C-13 gets one more review round for this.

### T6: Health: each repo's effective pre-commit hook in gitdir (tasks.md T5 + T6)
- verify: `bash tests/test-kit-health-precommit.sh && agent-verify fast`
- goal: with `ENABLE_PRECOMMIT=gitdir`, health FAILs (`pre-commit`) for each repo whose effective hook is neither the
  core's rendered hook nor holds R6's line, naming the repo and printing R6's step; `hookspath` is 0.5.0's output
- requirements: R8, R13, R14
- size: M (about 180 lines: a test of about 130; about 50 lines in `bin/kit-info`)
- milestones: M2
- owns:
  - tests (test-writer): `tests/test-kit-health-precommit.sh` (new), on scratch repos and a scratch workspace from both
    mocks, each enabled first with T4's enable. The cases:
    - gitdir, E is the core's hook (enable wrote it): no `pre-commit` FAIL;
    - gitdir, an existing hook that holds R6's line, as enable printed it: no FAIL; the same line with a trailing space,
      commented out, or with another kit name: FAIL;
    - gitdir, an existing hook without the line: one `FAIL pre-commit` line naming the repo and E, and after every
      check line a step equal to the one enable printed for that repo; `kit-info health` exits 1;
    - gitdir with a hooks path set (`.husky/pre-commit` holding the line, then not): read through E, PASS then FAIL;
    - the WARNs (Settled): the line present but `G/<KIT_NAME>-pre-commit` removed, then not executable, then changed;
    - a workspace with one repo of each kind: exactly the failing repos are named;
    - no `FAIL adapter` line comes from this check (`tools/kit-install.sh:68-70`);
    - `hookspath` (the defaults), both mocks: the health output on an enabled scratch repo and workspace, with the
      lines that depend on the machine (tools, disk, paths) dropped by fixed patterns, equals that of `bin/kit-info` as
      it is when T6 starts (kept in `$WORK` from the reference).
  - code (implementer): `bin/kit-info` only: `health_precommit` (Settled), called from `cmd_health` after the value
    checks; the steps printed at the end of `cmd_health`'s output. The header stays as it is (Settled).
- deps: T4
- before committing:
  - every `tests/test-kit-info*.sh`, `test-kit-hooks-health.sh`, `test-slots-kit-info.sh` (the help range),
    `test-install-mocks.sh`, `test-install.sh` and `test-install-check.sh` (install reads health);
  - `test-moab.sh` (preflight reads health; slow, start it first) and `test-contract.sh`;
  - `test-release-files.sh`, `test-clean.sh`, and T2's and T4's new tests.
- risk: medium. Health gates preflight and, through `FAIL adapter`, the installer; a FAIL with the wrong name would stop
  installs, and a check that passes a hook that doesn't run the core's check leaves F-5's gap open.

### T8: The notes file in the templates, and the release notes' last lines (tasks.md T7 + T8)
- verify: `bash tests/test-pipeline-notes-file.sh && agent-verify fast`
- goal: onboard, spec and the implementer name `{{PROJECT_NOTES_FILE}}` where they name AGENTS.md as the facts file,
  onboard drops its `@AGENTS.md` step unless the notes file is AGENTS.md, and every default render stays byte-identical
- requirements: R4, R11, R12, R13, R14. D-1 A
- size: M (about 115 lines: a test of about 100; 7 template lines; about 5 release-note lines)
- milestones: M2
- needs first: D-1 A's locked edit on the base (Needs attention 1). Without it, park T8 at its start.
- owns:
  - tests (test-writer): `tests/test-pipeline-notes-file.sh` (new), on both mocks and scratch copies. The cases:
    - with the default, the onboard, spec and implementer renders of both mocks have the sums in
      `tests/fixtures/render-0.4.0.sha256` (as S6 left it);
    - with `PROJECT_NOTES_FILE=CLAUDE.local.md`, the render differs from the default's only on the lines Settled lists:
      each names `CLAUDE.local.md` where it named AGENTS.md, onboard has no `@AGENTS.md` line and no line naming
      CLAUDE.md as an import target, and no `{{` is left;
    - with `docs/NOTES.md`, the same lines name it, and onboard has no `@AGENTS.md` line;
    - the three sources name the two names only in the forms design §5 gives;
    - the locked forward-only lists hold `ADDED_060` (a captured grep; this case skips with `# SKIP` when the files
      lack it, so the file can be committed before the edit; the lead's check in Needs attention 1 is the gate).
  - code (implementer): `skills/onboard/SKILL.md` (`:3`, `:24`, `:25`, `:35`, `:81`), `skills/spec/SKILL.md` (`:51`) and
    `agents/implementer.md` (`:10`) only; `docs/specs/core-enable-personal/release-notes.md`: the last lines (the notes
    file in the templates, and Known limits: D-2, Needs attention 5's first item).
- deps: T2
- before committing:
  - every `tests/test-pipeline*.sh` (with D-1 A's lines; `test-pipeline-render.sh` checks the fixture),
    `test-slot-templates.sh`, `test-steps-docs.sh`, `test-install-place.sh`, `test-install-review-s4b.sh` and
    `test-install.sh` (they render and install the templates);
  - `test-release-files.sh`, `test-clean.sh`, and T2's, T4's and T6's new tests.
- risk: low to medium. The templates are installed into every kit's skills; the default render is pinned by the
  fixture, so a change shows at once.
- wrap-up (the stage's, not a task): `agent-verify full` in the background; the review of T2-T8 with the Codex second
  opinion; one fix round; C-13's extra round (it touches the installer's enable and the pre-commit guard; AGENTS.md:
  a fix round there gets its own review); the verifier. Only then release-0-6-0.

## S7's exit criteria, and what proves each

| # | criterion (campaign.md, S7) | proved by |
|---|---|---|
| 1 | every core-enable-personal and release-0-6-0 task done; `tests/run.sh` passes with shellcheck run | each task's `agent-verify fast`; the lead's `agent-verify full` after T8; release-0-6-0 T2's `full` |
| 2 | `off` writes no root AGENTS.md or CLAUDE.md; `gitdir` writes no worktree file and leaves the config unchanged | T4 (R2 and R6 cases, the property) |
| 3 | an existing hook is never moved or overwritten; health FAILs for that repo until the core's check is wired in | T4 (the property, existing-hook cases); T6 (FAIL, then PASS with the line) |
| 4 | with the defaults, enable writes what 0.3.2 writes | the locked `tests/test-enable.sh` in T4; T4's defaults case; the verifier also runs one default enable with `v0.3.2`'s script on a scratch repo and lists any difference |
| 5 | review with the Codex second opinion and one more round; every confirmed finding fixed with a test or filed | this spec's wrap-up after T8 |
| 6 | VERSION, CHANGELOG and MIGRATION for 0.6.0 | release-0-6-0's plan, T2 |
| 7 | release-check passes and the tarball is built | release-0-6-0's plan, T3 |

## Night

S7 has 8 h (campaign Budget) for this spec and release-0-6-0. The figures it's based on are measured, from the
campaign journal and earlier plans' tables: S4's tasks took 10-44 min each (M about 35, L about 40-44) and its wrap-up
61 min; S5's T2-T8 (three M, one L) and four review rounds took about 5.8 h for 8 tasks; S5b's T12 took three fix rounds;
S5b's release took about 75 min. Each task figure includes the test-writer, the implementer, the locked suites and one
`fast` (about 5-6 min).

| step | estimate | running total |
|---|---|---|
| start: approval to the first task (S4: 17 min) | 15 min | 0.25 h |
| T2 interface (M; S5 T2 about 35) | 35 min | 0.85 h |
| T4 enable (L, a property test; S4 T5 44) | 50 min | 1.7 h |
| T6 health (M) | 35 min | 2.3 h |
| T8 notes file (M, small code) | 30 min | 2.8 h |
| wrap-up: full, reviewer and Codex, one fix round, C-13's extra round, verifier (S4 61 min; guard rounds run long) | 90 min | 4.3 h |
| release-0-6-0 T1, T2, its review, T3 (release-check in the background), verifier (its own plan; S5b's took 75 min) | 90 min | 5.8 h |
| **total** | **about 5.8 h, of 8 h** (this spec about 4.3 h) | |

- **What the total is.** An estimate from S4's, S5's and S5b's measured figures, not a measurement of these tasks.
- **Range: about 4.5-8.5 h.** The low end takes 30 min a task and S4's 61-min wrap-up. The high end takes 50 min a
  task, a second fix round and review for the guard round (S5b needed three), and one task retry (about 40 min).
- **What an overrun costs.** The release runs last. If the run is past 6 h when this spec's wrap-up ends, the lead
  still takes release T1 and T2, and T3 (release-check and the tarball) is the part the morning can finish, as S3's
  and S5's plans allowed. C-13's extra round never gives way to the release.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T2 | M | - | M2 | Interface: ENABLE_CORE_FILES, ENABLE_PRECOMMIT, PROJECT_NOTES_FILE, NOTES_IN_AGENTS, value checks, docs, fixtures, web mock, release notes |
| T4 | L | T2 | M2 | Enable: skip the core's files with off; the hook in the git directory with gitdir, never touching an existing hook; ignored paths not staged |
| T6 | M | T4 | M2 | Health: in gitdir, FAIL pre-commit for each repo whose effective hook neither is the core's nor runs it, with the step |
| T8 | M | T2 | M2 | Notes file: onboard, spec and implementer name PROJECT_NOTES_FILE; default renders byte-identical (needs D-1 A's locked edit) |

Critical path: T2 → T4 → T6, then the wrap-up. T8 is off it (it needs only T2 and the user's locked edit) but runs
last in index order. The whole spec waits on S6's merge, and release-0-6-0 waits on all of it.

```mermaid
graph TD
  S6["S6 core-hawthorne-fold, merged into main"] -.-> T2
  L["D-1 A: the user's locked edit (ADDED_060), before prep"] -.-> T8
  T2["T2 interface (M)"] --> T4["T4 enable (L)"]
  T4 --> T6["T6 health (M)"]
  T2 --> T8["T8 notes file in the templates (M)"]
  T6 --> W["wrap-up: full, review + Codex, C-13's extra round, verifier"]
  T8 --> W
  W -.-> R["release-0-6-0 T1, T2, T3"]
```
