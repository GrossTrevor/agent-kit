# core-0-6-1: plan

0.6.0's follow-ups (K-1 to K-10) and the run-safety fixes (FB-1 to FB-4), as a patch release: no adapter key or
function (R23). Cutting the release is release-0-6-1's.
Inputs: requirements.md (R1-R26, milestones M1-M2), design.md (§1-§9), tasks.md (T1-T17), decisions.md (D-1, D-2, D-3,
all decided A). The code was read on `ship/core-0-6-1` at `2db3223` (main, with the user's locked edits K-5, K-2 and
K-7 already committed, so M1 is met). Line references below are design.md's, spot-checked on `2db3223`.

## Open questions

None. D-1 to D-3 are decided (A, A, A), the three locked edits are on the base (`2db3223`), and nothing here needs a
production action. Interpretations the plan makes are under Settled, for the reviewer to check.

**Settled by the spec, the code, a decision or a precedent (noted so nobody asks again):**
- *Folded ids (precedent: core-config-trust D-1 A; core-enable-personal and core-hawthorne-fold did the same).*
  tasks.md's test-only T1, T3, T5, T7, T9, T11, T13 and T15 can't stand as tasks of their own: their verify is "fails
  until Tn+1", and once merged alone their red test fails `agent-verify fast` (`tests/run.sh` runs every
  `tests/test-*.sh`) on the ship branch, which both `/ship` and Hawthorne (its step 5) run after every merge. Both
  skills already run the test-writer, then the implementer, inside one task. So each test id is the test-writer step of
  the id after it: the test-writer commits `test(Tn): …` with only the files under *tests*, then the implementer commits
  `feat(Tn): …` with only the files under *code*. The order tasks.md asks for (tests before code, code after its tests)
  holds inside each id. The Task index lists T2, T4, T6, T8, T10, T12, T14, T16 and T17.
- *`kit-info forbidden`'s note (T2) goes in `lib/hawthorne/policy.sh`'s `hw_forbidden_list`, not `bin/kit-info`.*
  `bin/kit-info:772-776` only calls `hw_forbidden_list`, and keeping T2 out of `bin/kit-info` lets it run beside the
  kit-info chain. The label `skipping git hooks` stays byte-identical (`tests/test-contract-fold.sh:173` pins it as the
  guard's reason), and every existing `core|kit|BROKEN<TAB>label<TAB>ERE` line stays byte-identical
  (`tests/test-kit-guard-round2.sh:75-83` and `tests/test-kit-review-fixes.sh:133` read the ERE after
  `<TAB>label<TAB>`). The note is one extra line that starts with none of `core`, `kit` or `BROKEN` and holds no
  `<TAB>label<TAB>` field, so no reader takes it for an entry.
- *R2's property runs over a pinned list, not a glob.* `tests/test-hawthorne-plan-verifies.sh` compares the new reader
  with 0.6.0's over the `docs/specs/*/plan.md` files present on this branch (the 18 on main plus this plan), named in
  the test, each skipped when missing, and the whole case skipped without `$CORE/docs/specs` (R24). 0.6.0's reader is
  copied into the test as its reference (tests can't need this repo's git history, AGENTS.md Traps). A glob would
  turn a one-time property into a ban, in a test nobody can edit, on every future plan that relies on the fix.
- *This plan is in R2's set.* Every `- verify:` line here sits directly under its `### Tn` heading, and no other line
  starts with "verify:", so 0.6.0's reader and R1's give the same result for it.
- *M1 is met.* `2db3223` holds the three locked edits (`tests/test-kit-health-precommit.sh`,
  `tests/test-kit-info.sh`, `tests/test-enable-personal.sh`). Every task is on M2's path; none is on M1's.
- *T17's verify is `agent-verify fast`, not `full`.* No task here needs a build. The lead runs `agent-verify full` on
  the ship branch after T17 merges, in the background while the reviewer reads (as core-enable-personal did).
- *A live run isn't changed by this branch.* `hawthorne`, `kit-info` and `agent-verify` on PATH run the installed core
  (`~/.local/share/web-agent-kit/core/`), and the overlay's hooks point there. T2's guard and T4's lint act on a run
  only after release-0-6-1 syncs, when every 0.6.0 overlay needs `hawthorne overlay` and approving again (R19, FB-1's
  MIGRATION line in release-0-6-1).

## Needs attention

1. **Four tasks are L** (T6, T8, T10, T14, about 250-300 lines each). Each bundles several small fixes to one owned file
   (`lib/hawthorne/run.sh`, or `bin/kit-info` with `tools/kit-enable.sh`), and their new test files are most of the
   lines. Splitting would add serial tasks on the same file, with no parallelism gained. The reviewer reads them by
   design section.
2. **The `bin/kit-info` chain is the critical path:** T8 → T10 → T12 → T14 → T17. T8 and T10 also share
   `tools/kit-enable.sh`, T8 and T12 share `ADAPTER.md`. Start T8 first among the ready tasks.
3. **The extra (+1) review round** covers T2, T4, T8, T10 and T14 (guard, overlay, enable and kit-mode dispatch; AGENTS.md
   "A review's fix round gets its own review"). It is the stage's, after T17, with the Codex second opinion. Budget
   one more round after that for any fix round that touches the guard, hooks or enable.
4. **T10's repros.** design §5 maps p1, p2, p2b, p3, p7, p4 and p5 in the main checkout's
   `/home/trevorgross/kits/agent-kit-core/.agent/tmp/review-s7b-r2/`. That directory also holds
   `p6-head1-and-misc.sh` (HEAD^1 comparisons, a dangling `.git/hooks` link, inherited pathspec variables), which the
   design doesn't name. T10's test-writer reads it: a part that still reproduces on the base gets a case under the
   finding it belongs to; anything else is named in the hand-off, not fixed.
5. **The hooks-path text stays refused on a command line.** K-3 narrows only the `-n` reading. The forbidden entry still
   matches the config key spelled `core` dot `hooksPath` anywhere on a line, and `git config` in command position
   (`lib/hawthorne/policy.sh:60-62`). T8's and T10's agents write that text only with the file tools; commit subjects
   say "hooks path". No commit message holds the letters `-n` as a word.
6. **The user's step after T2 merges** (R26): remove CLAUDE.local.md's "run guard misreads" lesson. It isn't tracked, so
   no task can. The lead names it in the hand-off.
7. **e2e: no e2e task.** `kit-info slots e2e` gives the kit's Playwright slot (`npx playwright test`), which is for UI
   and HTTP journeys. This spec changes command-line tools, hooks, health and templates; each test drives `$CORE/bin/*`,
   `$CORE/tools/*` and `$CORE/hooks/*` end to end on scratch repos and workspaces, as core-enable-personal and
   core-hawthorne-fold did.
8. **Two `agent-verify` runs in one checkout wipe each other's logs** (CLAUDE.local.md). Worktree tasks are fine side
   by side; nobody starts a second run in the main checkout while one is going.

## How the plan is built

- **One package.** `agent-verify paths` shows one root, no package graph. `fast` is `tests/run.sh` (every
  `tests/test-*.sh`, then shellcheck 0.11): about 4-5 minutes. Run the next task's test-writer while it runs.
- **Verify lines.** Each task's verify is its own new test files, then `agent-verify fast`, once, in one backticked
  command. `- verify:` sits straight under each `### Tn` heading, before any bullet that names another id (AGENTS.md:
  `hw_plan_verifies`).
- **Tests first, inside each id.** The test-writer writes only the files under *tests* and commits `test(Tn): …`; the
  implementer writes only the files under *code* and commits `feat(Tn): …` (`kit-status --check` reads those
  subjects). A wrong test goes back to the test-writer as a new file: once committed, a test is locked (AGENTS.md: never
  `git reset` to edit it).
- **Parallel waves** (disjoint owned files):
  - wave 1: T2, T4, T6, T8;
  - wave 2: T10 (after T8), T16 (after T6);
  - wave 3: T12 (after T10);
  - wave 4: T14 (after T12);
  - wave 5: T17 (after everything).

  A Hawthorne run takes them one at a time; index order then puts the guard first, as tasks.md asks.
- **Frozen here:** every existing `tests/test-*.sh`, `tests/lib.sh`, `tests/run.sh`, `tests/stub-claude.sh`,
  `tests/install-fixtures.sh` and both mocks (additions only, none expected); `lib/adapter.sh`'s key and function
  tables; `templates/settings.json`; `hooks/kit-*.sh` and `hooks/kit-record-verify.sh`; `lib/kit-common.sh`,
  `lib/kit-rules.sh`; README.md, MIGRATION.md, CHANGELOG.md and VERSION (release-0-6-1's). A task that needs a file it
  doesn't own stops and reports it.
- **Rules for every task (R23, R24, AGENTS.md Traps):**
  - A new test file is mode 100755 (`git ls-files -s`), `shellcheck -x -S style` clean from the repo root (0.11:
    SC2329, SC2154 after `printf -v`), and holds no run of twelve digits (write `touch -d @<epoch>`).
  - Tests source `tests/lib.sh` and call the core by path (`$CORE/bin/…`, `$CORE/tools/…`), never what's on PATH.
    Enable and Hawthorne run only on scratch repos and workspaces under `$WORK`, under `tests/lib.sh`'s `HOME`, on both
    mocks (`tests/mocks/web`, `tests/mocks/workspace`). K-4's cases set `GIT_CONFIG_GLOBAL` and `GIT_CONFIG_SYSTEM` to
    scratch files. Never run `tools/kit-install.sh` for real.
  - Capture first, then grep; never `cmd | grep -q` under `pipefail`; never `while … done < <(cmd)` where an empty
    result would mean "allow".
  - A test that reads `docs/specs/` skips without `$CORE/docs/specs`, printing `# SKIP`.
  - In the agents' own commands: one git command per Bash call; a scratch repo's branch is never named like the base;
    commit named paths only, never `-A`. Synthetic data only.
  - Before committing, run the locked tests the task lists, unchanged. `agent-verify fast` then runs them all.

## Tasks

### T2: The run guard: base checks only in the run's repos, and `-n` read outside quotes (tasks.md T1 + T2)
- verify: `bash tests/test-hawthorne-guard-commit-misreads.sh && agent-verify fast`
- reverted: by the user's decision core-0-6-1 D-6 B (revert 516852a; the user's removal of its tests, 87e9762). The
  guard is 0.6.0's and K-3 (R6-R8) moves to 0.6.2; the verify above names a test file that no longer exists.
- goal: stop the gate and run guard refusing commits in unrelated repos on a base-named branch, and `-n` inside a
  quoted message, while every 0.6.0 refusal on a run repo and every real `-n` still refuses
- requirements: R6, R7, R8 (and R23 for the locked contract tests)
- size: M (about 190 lines: a test of about 120; the quote-aware reading in `policy.sh` about 50; the common-dir check
  about 15; the two hook call sites and the note about 5)
- milestones: M2
- owns:
  - tests (test-writer): `tests/test-hawthorne-guard-commit-misreads.sh` (new). Every case on both sides, on both hooks
    (`hooks/hawthorne-gate.sh` and `hooks/hawthorne-guard.sh`), written with `-""n` as the existing tests do:
    - a scratch repo under TMPDIR on `main`: `git commit -m x` allowed; the run's checkout on its base, and a linked
      worktree of it on the base, refused;
    - `git -C <scratch> commit` from the checkout allowed; `git -C <checkout> commit` from scratch refused;
    - `git commit -m 'turn on -n mode'` allowed; `git commit -n -m x`, `-m x -n` and `-qnm x` refused;
    - `bash -c 'git commit -n -m x'`, an unbalanced quote, and a `$'…'` message holding `-n` refused;
    - an unreadable run common dir refuses;
    - `kit-info forbidden` still lists cleanly, with the note line, and the entry's label and ERE line unchanged.
  - code (implementer):
    - `lib/hawthorne/policy.sh`: `hw_touches_base` (`:161-174`) takes the main checkout, compares
      `git -C <dir> rev-parse --path-format=absolute --git-common-dir` with the run's repos' (`kc_repos` in a
      workspace), returns 1 on no match before the branch check, and refuses when the run's own common dir can't be
      read; `hw_forbidden` reads the hook-skip entry (`:62`, its `-…n…` alternative) on the line with quoted text
      blanked by a quote-tracking scanner (as `hw_simple_command`, `:178-194`) and on each quoted string's own text,
      and on the raw line when the scanner can't parse it (unbalanced quote, `$'`); the note in `hw_forbidden_list`
      (Settled);
    - `hooks/hawthorne-gate.sh` (`:62`) and `hooks/hawthorne-guard.sh` (`:50`): pass the main checkout.
- deps: none
- before committing, these locked suites pass unchanged: `tests/test-contract.sh`, `tests/test-contract-fold.sh`, every
  `tests/test-hawthorne*.sh`, `tests/test-kit-guard-round2.sh`, `tests/test-kit-guard-forms.sh`,
  `tests/test-kit-review-fixes.sh`, `tests/test-kit-actions-forbidden.sh`.
- risk: high. The run guard is the fail-closed boundary of an unattended run, and this narrows two readings. Each
  narrowing has a refused twin; anything the scanner can't read falls back to the raw line. +1 review.

### T4: The overlay's `crossSessionInbound: refuse`, and its lint (tasks.md T3 + T4)
- verify: `bash tests/test-hawthorne-overlay-cross-session.sh && agent-verify fast`
- goal: every run overlay sets the top-level `"crossSessionInbound": "refuse"`, and lint, approve, start and resume
  refuse an overlay without it or with another value, saying which key and how to fix it
- requirements: R19
- size: M (about 110 lines: a test of about 80; `overlay.sh` about 20; `session.sh` about 10 if needed)
- milestones: M2
- owns:
  - tests (test-writer): `tests/test-hawthorne-overlay-cross-session.sh` (new):
    - `hawthorne overlay` writes the key at the top level, and `lint-overlay` passes;
    - the key removed, or set to `hold` or `accept`: lint exits 2 naming the key and the fix (`hawthorne overlay`, then
      approve again), not "holds a forbidden rule";
    - `approve` refuses such an overlay; `start` and `resume` refuse one edited after approval;
    - both mocks.
  - code (implementer):
    - `lib/hawthorne/overlay.sh`: `hw_overlay_json` (`:227-237`) adds the key; `cmd_lint_overlay` (`:239-263`) checks
      it first, with its own message, before the whole-settings comparison;
    - `lib/hawthorne/session.sh`: only if start's or resume's message needs it (`:208` passes `--settings`).
- deps: none
- before committing, these locked suites pass unchanged: every `tests/test-hawthorne*.sh` (the settings-files ones
  especially), `tests/test-contract.sh`, `tests/test-contract-fold.sh`, `tests/test-moab.sh` (slow).
- risk: high. The overlay is what an unattended run may do; this only tightens, but every 0.6.0 overlay must be
  rewritten and approved again (release-0-6-1's MIGRATION). +1 review.

### T6: The run fixes: the plan reader, newline names, the start commit, unmerged done tasks (tasks.md T5 + T6)
- verify: `bash tests/test-hawthorne-plan-verifies.sh && bash tests/test-hawthorne-dirty-newline-names.sh && bash tests/test-hawthorne-init-unmerged-done.sh && bash tests/test-hawthorne-ship-base-sha.sh && agent-verify fast`
- goal: `verify:` lines file under the heading's task only; a newline in a changed path reads as dirty; `next` gives a
  `start` commit and the skill cuts a ship from it; init refuses a done task whose branch isn't merged into its start
- requirements: R1, R2, R9, R20, R21 (D-3 A), R4 (the skill's sums only)
- size: L (about 280 lines: four tests of about 50 each; `run.sh` about 40; the skill about 5; the fixture 2-3 lines)
- milestones: M2
- owns:
  - tests (test-writer), all new:
    - `tests/test-hawthorne-plan-verifies.sh`: `### T3`, then `- deps: T2`, then `- verify:` files under T3; the
      backticked deps form does the same; `### T3: title` and `### T3 — title`; a verify under
      `## How the plan is built` goes to no task; Task index rows are ignored; [PROPERTY] R2 over the pinned plan list
      (Settled), with core-0.3.1's T3, T7, T13 and T15 moving from T2, T6, T12 and T14, skipping without `docs/specs`;
    - `tests/test-hawthorne-dirty-newline-names.sh`: a tracked file named `$'\n'` with an edit makes both functions
      print a line; the fold refuses and the edit survives; preflight and start say "not clean"; ordinary paths print
      byte-identical output; a clean tree prints nothing;
    - `tests/test-hawthorne-init-unmerged-done.sh`: an unmerged done T1 makes init refuse, naming the spec, task and
      branch, with both fixes, and no run file written; `--from` the holding branch passes; merged into the base
      passes; a deleted branch passes; an existing ship holding T1 passes;
    - `tests/test-hawthorne-ship-base-sha.sh`: `next.start` equals `base_sha`; with `--from`, the branch; the base
      moved after start leaves `start` alone; a workspace gives a per-repo object; the rendered skill says `<start>`;
      `from` is unchanged.
  - code (implementer):
    - `lib/hawthorne/run.sh`: `hw_plan_verifies` (`:301-314`, design §1); `hw_tree_dirty` (`:137-147`) and
      `hw_repo_dirty` (`:828-838`) print `"${p//$'\n'/\\n}"`; `next` (`:440`) adds `start: ($s.from // .base_sha)`,
      per repo in a workspace; init (`:389-395`) checks `merge-base --is-ancestor <branch> <start>` for each done task
      with a recorded branch `hw_repo_with_branch` finds, and dies before writing the run file, naming each;
    - `skills/hawthorne/SKILL.md` (`:112-114`): `git switch -c <ship> <start>`, never the base by name;
    - `tests/fixtures/render-0.4.0.sha256`: the hawthorne skill's sums (`SHOW_SUMS=1 bash
      tests/test-pipeline-isolation.sh`), with a header line naming FB-2 (design §9).
- deps: none
- before committing, these locked suites pass unchanged: every `tests/test-hawthorne*.sh`, `tests/test-contract.sh`,
  `tests/test-contract-fold.sh`, `tests/test-pipeline-isolation.sh` and every test that reads the render fixture
  (`tests/test-pipeline-*.sh`, `tests/test-enable-templates.sh`), `tests/test-moab.sh` (slow; `tests/stub-claude.sh:76`
  reads `from`).
- risk: medium. Run state and init: FB-3 refuses where 0.6.0 started silently, with both ways out in the message. The
  fixture is shared with T16 (serial).

### T8: Health FAILs a broken companion; the guarded line for a global or system hooks path (tasks.md T7 + T8)
- verify: `bash tests/test-kit-health-companion-fail.sh && bash tests/test-enable-personal-global-hookspath.sh && agent-verify fast`
- goal: a missing, non-executable or stale `<KIT_NAME>-pre-commit` behind R6's line is a health FAIL with a chmod step
  where it applies, and enable prints (and health accepts) the guarded line when the hooks path comes from the global
  or system config
- requirements: R10 (K-5), R11 (K-4), R14 (global, system and local starting states)
- size: L (about 250 lines: two tests of about 85 each; `bin/kit-info` about 30; `tools/kit-enable.sh` about 30;
  ADAPTER.md about 5)
- milestones: M2
- owns:
  - tests (test-writer), both new:
    - `tests/test-kit-health-companion-fail.sh`: a companion that exits 0, a removed one and one at mode 644 each FAIL
      (exit 1); the 644 one also gets a numbered `chmod` step; a current companion: no FAIL; a linked worktree's FAIL
      names it;
    - `tests/test-enable-personal-global-hookspath.sh`: a global hooks path makes enable print the guarded line, not
      R6's; a hook holding the guarded line with a current companion: no FAIL; the companion removed: FAIL; a repo
      without the kit still commits through the global hook; a local hooks path still gets R6's line; [PROPERTY] R14
      over global, system and local starting states (no existing hook moved, overwritten, chmodded or deleted).
  - code (implementer):
    - `bin/kit-info`: `:416-417` WARN → `hline FAIL` with commit 449b086's three texts; the comments at `:345` and
      `:415`; a non-executable companion joins `KI_PC_X`; `:413` accepts the guarded line as a whole line only for a
      global or system scope. Nothing else in the file;
    - `tools/kit-enable.sh`: `git config --show-scope --get` for the hooks path (`:146`); for `global` or `system` the
      step's line is design §5's guarded line, once per hooks path in a workspace; `:242` accepts it only for those
      scopes. Enable never chmods the companion;
    - `ADAPTER.md`: the gitdir paragraph (`:446`) names the scope and the guarded line.
- deps: none
- before committing, these locked suites pass unchanged: `tests/test-kit-health-precommit.sh` (as the user edited it),
  every `tests/test-enable*.sh`, every `tests/test-install*.sh`, every `tests/test-kit-info*.sh`,
  `tests/test-kit-hooks-health.sh`, `tests/test-precommit-git-fails.sh`, `tests/test-steps-docs.sh`.
- risk: high. Health and enable on the user's own hooks and git config; K-5 tightens (a stale companion now FAILs).
  Tests use scratch git config files only. +1 review.

### T10: The s7b r2 findings and the shadowed-hook note (tasks.md T9 + T10)
- verify: `bash tests/test-enable-personal-review-s7b-r2.sh && bash tests/test-enable-hookspath-shadow.sh && agent-verify fast`
- goal: close review s7b r2's six findings in enable and health, and have enable name an existing
  `.git/hooks/pre-commit` that setting the hooks path will stop, leaving it untouched
- requirements: R12 (K-7, D-2 A), R13 (K-8), R14 (the shadowed-hook state)
- size: L (about 300 lines: two tests of about 100 each; `tools/kit-enable.sh` about 50; `bin/kit-info` about 30;
  `lib/common.sh` about 5)
- milestones: M2
- owns:
  - tests (test-writer), both new, turning the repros in
    `/home/trevorgross/kits/agent-kit-core/.agent/tmp/review-s7b-r2/` into cases (Needs attention 4):
    - `tests/test-enable-personal-review-s7b-r2.sh`, one case per finding: R2-1 a worktree with its own hooks path is
      checked; R2-2 a listed non-directory FAILs, a prunable one doesn't; R2-3 each of `exit`, `return` and
      `exec cmd` ends the hook, `exec <file` doesn't; R2-4 a hooks path holding a newline FAILs or refuses; R2-5
      `ln -T` onto an existing directory name; R2-6 a failed add reports staged and unstaged paths;
    - `tests/test-enable-hookspath-shadow.sh`: an existing `.git/hooks/pre-commit` gets the note ("stops running once
      core.hooksPath is set"), its bytes unchanged; no hook, no note; a dangling link gets the note; a foreign hooks
      path gets only 0.6.0's note; a workspace gets a note per repo.
  - code (implementer), design §5's table:
    - `bin/kit-info`: R2-1 (`:388-391`), R2-2 (`:392-396`, `git worktree list --porcelain -z`), R2-4 (`:384`, read
      with a sentinel);
    - `tools/kit-enable.sh`: R2-1 (`:146-151`), R2-2 (`:152-158`), R2-4 (`:144`), R2-5 (`:186`, `ln -T --`), R2-6
      (`:283-296`), and K-7's note before `:258` (`notes+=`);
    - `lib/common.sh`: R2-3 and S7B-4, the end-of-hook regex (`:318`).
- deps: T8 (shares `bin/kit-info` and `tools/kit-enable.sh`)
- before committing, these locked suites pass unchanged: `tests/test-enable-personal.sh` (as the user edited it),
  `tests/test-enable-personal-review-s7b-r1.sh`, `tests/test-enable-personal-review-s7b-health.sh`, every
  `tests/test-enable*.sh`, `tests/test-kit-health-precommit.sh`, every `tests/test-install*.sh`,
  `tests/test-kit-common.sh`, and T8's two new files.
- risk: high. Enable writes in the user's repos and `lib/common.sh` is sourced widely; R2-3 widens the end-of-hook
  reading, which only adds FAILs. +1 review.

### T12: Template conditions stack; the ship skill's three per-repo lines (tasks.md T11 + T12)
- verify: `bash tests/test-kit-info-render-stack.sh && agent-verify fast`
- goal: a template line with several leading `{{?K}}`/`{{!K}}` prefixes renders only when all hold, with every prefix
  stripped and any unknown key an error, and the ship skill's three per-repo lines stay out of in-place workspaces
- requirements: R3, R4, R5 (D-1 A)
- size: M (about 150 lines: a test of about 100; `cmd_render` about 15; the ship skill about 6; help and ADAPTER.md
  about 4)
- milestones: M2
- owns:
  - tests (test-writer): `tests/test-kit-info-render-stack.sh` (new): `{{?A}}{{?B}}` keeps the line only with both set
    and prints no `{{`; `{{?A}}{{!B}}` in both orders; a typo in the second prefix exits 2 naming it; a workspace
    in-place ship render holds none of the three lines and none of the strings `tests/test-pipeline-isolation.sh:251-283`
    refuses; workspace `worktree` and `caller` renders keep them; [PROPERTY] R4: every default render matches
    `tests/fixtures/render-0.4.0.sha256` on both mocks.
  - code (implementer):
    - `bin/kit-info`: `cmd_render` (`:745-754`) loops over leading prefixes (design §2); the help line `:19` says "one
      or more leading prefixes" and the header keeps its line count;
    - `skills/ship/SKILL.md`: `:10`, `:87` and `:173` get `{{?WORKSPACE}}{{!AGENT_IN_PLACE}}` (WORKSPACE first), and
      `:10` and `:87` get `{{?WORKSPACE}}{{?AGENT_IN_PLACE}}` variants (design §2's texts);
    - `ADAPTER.md` (`:547-548`): "one or more leading prefixes".

    The default renders don't move, so the fixture isn't touched; if they do, stop and report.
- deps: T10 (shares `bin/kit-info`; with T8, `ADAPTER.md`)
- before committing, these locked suites pass unchanged: `tests/test-kit-info.sh` (as the user edited it), every
  `tests/test-pipeline*.sh` (`test-pipeline-ship.sh:247-256` greps `^\{\{\?WORKSPACE\}\}`), `tests/test-steps-docs.sh`,
  `tests/test-enable-templates.sh`, every `tests/test-kit-info*.sh`.
- risk: medium. The renderer feeds every template in every kit; R4's byte-identical property is the guard.

### T14: Kit modes with whitespace, audit rows, the per-repo vendored list, `owns`-only repo reading (tasks.md T13 + T14)
- verify: `bash tests/test-verify-kit-reserved-ws.sh && bash tests/test-verify-audit-rows.sh && bash tests/test-verify-values-ws-vendored.sh && bash tests/test-status-check-workspace-owns.sh && agent-verify fast`
- goal: a kit mode value holding any whitespace reserves each word in driver and health; audit rows keep four columns
  whatever the path and git settings; a workspace's value rules use each repo's own vendored list; `kit-status --check`
  reads workspace repos only from `owns`
- requirements: R15, R16 (K-9), R17, R18 (K-10)
- size: L (about 300 lines: four tests of about 55 each; `bin/agent-verify` about 15; `bin/kit-info` about 5;
  `audit.sh` about 15; `scan.sh` about 15; `check.sh` about 20)
- milestones: M2
- owns:
  - tests (test-writer), all new:
    - `tests/test-verify-kit-reserved-ws.sh`: `quick<TAB>-v` is refused (exit 2, no trusted stamp) and FAILs health;
      `"quick -v"` agrees between driver and health; the help under `script(1)` lists no reserved name;
    - `tests/test-verify-audit-rows.sh`: a tab in a path, in a value row and in an env-file row, gives four columns;
      `grep.column=true` and `color.grep=always` (scratch git config) still give the anchored row;
    - `tests/test-verify-values-ws-vendored.sh`: the fail-open case is flagged and the fail-closed case is clean, in
      `full` and in `audit`; a single repo is unchanged; the same with `-v`;
    - `tests/test-status-check-workspace-owns.sh`: a prose mention alone, no MISMATCH; `owns` in two repos with the
      branch in one, one MISMATCH; a continuation line counts; a backticked path counts; a plan without `owns` reads as
      in 0.6.0.
  - code (implementer), design §6-§7:
    - `bin/agent-verify`: `:53` normalises with `${km_fast//[[:space:]]/ }` and matches whole words; the help listing
      (`:82-88`) skips reserved names. The header keeps its line count;
    - `bin/kit-info`: `:255`, the same normalising. Nothing else in the file;
    - `lib/verify/audit.sh`: `:74` and `:122` escape `\`, tab, newline and CR; `:81` and `:112` run
      `git -c grep.column=false -c color.grep=never grep --no-color`;
    - `lib/verify/scan.sh`: `AV_VENDORED` (`:251`) rebuilt when `ROOT` changes (`AV_VALUES_ROOT`), warnings still once
      per run (`:227-230`);
    - `lib/status/check.sh`: `check_branches_ws` (`:41-57`) reads repo paths from `- owns:` bullets and their indented
      continuation lines, else the whole plan.
- deps: T12 (shares `bin/kit-info`)
- before committing, these locked suites pass unchanged: every `tests/test-verify*.sh` (`kit-modes`, `kit-review-s3`,
  `audit`, `audit-values`, `workspace`, `vendored-warn*`, `scan`, `stamp`), `tests/test-kit-info-verify-kit.sh`,
  `tests/test-kit-stamp-trusted.sh`, `tests/test-stamp-record.sh`, every `tests/test-status*.sh`.
- risk: high. Q1 is kit-mode dispatch next to where the trusted stamp is recorded (it fails open today); R17 changes
  which files the value scanner exempts. +1 review (Q1).

### T16: One git command per Bash call, in both agents (tasks.md T15 + T16)
- verify: `bash tests/test-agents-one-git-command.sh && agent-verify fast`
- goal: the rendered implementer and test-writer say to run one git command per Bash call, never chained, in every
  isolation mode; the gate is unchanged
- requirements: R22 (FB-4), R4 (the agents' sums only)
- size: S (about 50 lines: a test of about 40; two agent lines; the fixture 2-4 lines)
- milestones: M2
- owns:
  - tests (test-writer): `tests/test-agents-one-git-command.sh` (new): each of the four renders (web and workspace,
    implementer and test-writer), plus the in-place render, holds the rule; the gate still denies
    `git add x && git commit -m y`.
  - code (implementer):
    - `agents/implementer.md` (after `:32-34`) and `agents/test-writer.md` (after `:25-27`): design §8's line,
      unconditional;
    - `tests/fixtures/render-0.4.0.sha256`: the two agents' sums, with a header line naming FB-4.
- deps: T6 (shares the render fixture)
- before committing, these locked suites pass unchanged: `tests/test-pipeline-agents.sh`,
  `tests/test-pipeline-isolation.sh`, every `tests/test-pipeline*.sh`, `tests/test-contract.sh`.
- risk: low. Agent text and fixture sums; the gate doesn't change.

### T17: AGENTS.md's two workaround lessons go; the release notes (tasks.md T17)
- verify: `agent-verify fast`
- goal: remove the lessons K-1 and K-2 make obsolete, and write the CHANGELOG lines release-0-6-1 will use
- requirements: R25, R26 (and R23: the three locked edits named with their decisions)
- size: S (about 45 lines)
- milestones: M2
- owns:
  - code (no test-writer: docs only; R25 and R26 are checked by the reviewer, below):
    - `AGENTS.md`: delete "Template conditions don't stack" and "A plan's `verify:` goes straight under its task
      heading"; nothing else;
    - `docs/specs/core-0-6-1/release-notes.md` (new): the CHANGELOG lines, naming each behaviour change (K-5's WARN
      becomes a FAIL; FB-1's overlays need approving again; FB-3's refusal; K-1's moved verifies; K-7's note; the run
      guard's fewer false refusals), the new test files, and the three locked edits with their decisions (K-5:
      core-enable-personal D-6 A; K-2: D-1 A; K-7: D-2 A).
- deps: T2, T4, T8, T10, T12, T14, T16 (it names what they shipped, and the lessons go only once their fixes land)
- the reviewer checks: neither lesson heading is left in AGENTS.md (a captured `grep -c`, 0 each); every behaviour
  change in R25 and every new test file is named in the notes. The lead then runs `agent-verify full` on the ship
  branch.
- risk: low. Docs only.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T2 | M | - | M2 | Run guard: base checks only in the run's repos, -n read outside quotes (tests T1 + code) |
| T4 | M | - | M2 | Overlay sets crossSessionInbound refuse; lint, approve, start and resume refuse without it (tests T3 + code) |
| T6 | L | - | M2 | Run fixes: plan reader, newline names, next.start, init refuses unmerged done tasks (tests T5 + code) |
| T8 | L | - | M2 | Health FAILs a broken companion; guarded line for a global or system hooks path (tests T7 + code) |
| T10 | L | T8 | M2 | Review s7b r2 findings and the shadowed-hook note in enable and health (tests T9 + code) |
| T12 | M | T10 | M2 | Stacked template conditions; ship skill's per-repo lines gated (tests T11 + code) |
| T14 | L | T12 | M2 | Kit modes with whitespace, audit rows, per-repo vendored list, owns-only reading (tests T13 + code) |
| T16 | S | T6 | M2 | One git command per Bash call in implementer and test-writer (tests T15 + code) |
| T17 | S | T2,T4,T8,T10,T12,T14,T16 | M2 | Remove AGENTS.md's two lessons; release notes |

## DAG

```mermaid
graph TD
  T2[T2 run guard +1] --> T17[T17 lessons, release notes]
  T4[T4 overlay key +1] --> T17
  T6[T6 run fixes] --> T16[T16 one git command]
  T16 --> T17
  T8[T8 companion FAIL, guarded line +1] --> T10[T10 s7b r2, shadow note +1]
  T10 --> T12[T12 stacked conditions]
  T12 --> T14[T14 kit modes, workspaces +1]
  T14 --> T17
```
