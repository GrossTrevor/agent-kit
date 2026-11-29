# core-pipeline-places: in-place agents, personal specs, and hand-off steps from a kit template

Piece d of campaign core-0-4-0 (stage S4), shipping in 0.5.0. Plan items C-6, C-7 and C-8 of `~/kits/core-0.4.0-plan.md`,
with its flags F-10 (the three isolation values) and F-18 (a hand-off key separate from the morning one). Neither file
ships; this spec carries what the work needs. It builds on cut 1 (0.4.0) as merged.

**Status:** approved by the user at S3's check-in, 2026-11-28, as written (written in a linked worktree on 2026-11-27).
It was written before the cut 1 switch, so the campaign's risk "the work kit's needs moved since the 2026-11-23 plan"
still applies: say if the switch showed anything new. R27-R31 and T11 (round 2's fixes) were added at S4's check-in,
2026-11-29, under D-10 A, with the user's approval, and run first in stage S5.

**Decisions:** D-1 A (R12's exclude step), D-2 A (the user's forward-only edit of three locked tests, so R26's
"no edit" doesn't hold), D-3 A (renders checked against 0.4.0) and D-4 A (one step per repo), D-5 to D-9 A (the S4
run's, confirmed by the user) and D-10 A (round 2's fixes before 0.5.0, as T11), all in decisions.md.

**Already decided:** campaign D-1 A (these three are piece d of 0.5.0, in S4), D-4 A and D-10 A (S4 is Saturday day).
The plan's F-10 and F-18 are taken as written.

## Context

**The problem.** Three gaps keep a kit's workspace specs from finishing /ship and a run on 0.4.0:
- **C-6.** The test-writer and implementer always render `isolation: worktree` (`agents/test-writer.md:5`,
  `agents/implementer.md:5`). Some build systems can't build a repo in a git worktree outside the workspace layout, so
  their tasks must run in place, one at a time. A kit with both shapes still wants worktrees where they work.
- **C-7.** /ship's step 1 needs the spec "committed on the base branch" (`skills/ship/SKILL.md:11-15`). A kit whose
  specs are personal can't do that: the workspace root isn't a repo, or the specs are excluded from git. kit-status
  and Hawthorne already read the live copy (`spec_cat`, `lib/status/store.sh:112`; `hw_spec_cat`,
  `lib/hawthorne/run.sh:140`).
- **C-8.** /ship's hand-off is fixed text: push, then open the review unit in the browser (`skills/ship/SKILL.md:64-118`).
  A kit whose review system has no push needs its own steps. The morning report already renders kit steps from a
  template (`MORNING_ACTIONS_TEMPLATE`, `hw_actions_for` at `lib/hawthorne/report.sh:91-126`).

**Who uses it:** kit authors (three adapter keys, one function), the lead running /ship or a run, and the user reading
the hand-off.

**Why now:** the work kit's pipeline switch (its D-8) waits on all three.

## Requirements

### In-place agents (C-6)
- R1. THE core SHALL have an adapter key `AGENT_ISOLATION`: `worktree` (the default), `none` or `caller`.
- R2. WHEN `AGENT_ISOLATION=worktree` THE rendered test-writer and implementer SHALL carry `isolation: worktree`, and
  every rendered agent and skill SHALL be byte-identical to 0.4.0's.
- R3. WHEN `AGENT_ISOLATION` is `none` or `caller` THE rendered test-writer and implementer SHALL omit the
  `isolation:` line.
- R4. WHEN `AGENT_ISOLATION=none` THE ship and hawthorne skills SHALL run each task in place, one at a time:
  - the test-writer, then the implementer, in the main checkout of each repo the task changes, on
    `<BRANCH_PREFIX><slug>`;
  - the test-writer commits its tests before the implementer starts, so the test guard's HEAD lock covers them;
  - no fan-out and no task branches;
  - the skill's worktree steps (merges, the scratch worktree for mutations, the cleanup step) are replaced by their
    in-place forms.
- R5. WHEN `AGENT_ISOLATION=caller` THE skills SHALL run `kit-info isolation` in the place a task will run, before each
  spawn. They pass `isolation: worktree` when it prints `worktree`, and follow R4 for that task when it prints `none`.
- R6. THE core SHALL have `kit-info isolation [<dir>]`. It prints `worktree` or `none` for the place (default: the
  current directory), from an optional adapter.sh function `kit_isolation <root>`, where `<root>` is the repo root
  holding `<dir>`. Undefined, it prints `worktree` without calling anything. The function's exits are:
  - 0, printing `worktree` or `none`: that answer;
  - 3: `worktree`;
  - anything else, or other output: `none` with a warning on stderr. In place is the safe answer, because it can't
    lose the HEAD lock, and `kit-info health` FAILs.
  `AGENT_ISOLATION` other than `caller` never calls it.
- R7. [PROPERTY] An implementer running in the main checkout SHALL be refused an edit of a test committed at HEAD,
  as one in a worktree is (`hooks/kit-guard-tests.sh:72-76`). The protected-test and base-branch rules SHALL hold
  there unchanged. This is the plan's probe: with the hook read as it is, no hook change is expected. If the test
  shows one is needed, it only tightens.
- R8. `kit-info health` SHALL FAIL for an `AGENT_ISOLATION` value other than the three, and for `caller` without
  `kit_isolation` defined. `caller` with no function would always print `worktree`, which is `worktree` with extra
  steps.

### Personal specs (C-7)
- R9. THE core SHALL have an adapter key `SPECS_TRACKED`: `yes` (the default) or `no`.
- R10. WHEN `SPECS_TRACKED=yes` THE rendered ship and hawthorne skills and every agent SHALL be byte-identical to
  0.4.0's.
- R11. WHEN `SPECS_TRACKED=no` THE ship skill's precondition SHALL become: the spec exists and is approved under the
  main checkout's `SPECS_DIR`. The kit config is still committed and the tree is still clean in each repo. The skills
  SHALL NOT commit `plan.md` or `decisions.md` on the ship branch, and every agent brief SHALL name the spec by its
  absolute path in the main checkout.
- R12. WHEN `SPECS_TRACKED=no` AND a repo's `SPECS_DIR` is inside the repo but not ignored by git THE ship skill's
  precondition and `hawthorne init` SHALL stop with a numbered step that adds it to `.git/info/exclude` (brief 1, A).
  Untracked spec files would otherwise fail the clean-tree check (`hw_tree_dirty`, `lib/hawthorne/run.sh:129-137`),
  or get committed by a `git add`. The ship skill checks it with a new `kit-info specs-ignored [<dir>]`: exit 0 when
  every repo's `SPECS_DIR` is ignored or outside it, 1 printing each repo that isn't.
- R13. `hawthorne init` on a workspace whose root isn't a git repo SHALL find a spec under the root's `SPECS_DIR`
  without a commit. With `SPECS_TRACKED=yes`, init SHALL be as in 0.4.0.
- R14. `kit-info health` SHALL FAIL for a `SPECS_TRACKED` value other than `yes` or `no`.

### Hand-off steps from a template (C-8)
- R15. THE core SHALL have an adapter key `HANDOFF_TEMPLATE`, a path (`@KIT@` and `@CORE@` expand), default empty. The
  template uses the morning-actions syntax and variables (ADAPTER.md, "Reviews"):
  - `step:` and `note:` lines;
  - `{{SHIP}}`, `{{BASE}}`, `{{SLUG}}`, `{{TITLE}}`, `{{EVIDENCE}}`, `{{EVIDENCE_Q}}`, `{{REPO}}`, `{{REVIEW_UNIT}}`;
  - `{{?EVIDENCE}}` and `{{!EVIDENCE}}` lines.
- R16. THE core SHALL have `kit-status handoff <slug>`, which prints the hand-off steps from `HANDOFF_TEMPLATE`, numbered
  from 1, through the morning report's renderer. In a workspace it prints one group per repo the spec's ship branch
  exists in, each headed by the repo. It reads only, so it runs in a linked worktree too. It exits:
  - 2, with a message naming the key, when the key is empty or the file is missing;
  - 1 for an unknown slug.
- R17. [PROPERTY] The output SHALL pass `steps_lint --generated` (`lib/steps.sh`). The renderer is shared, so the
  morning report's output SHALL stay byte-identical to 0.4.0's for the same template.
- R18. WHEN `HANDOFF_TEMPLATE` is set THE ship skill's hand-off SHALL say to run `kit-status handoff <slug>` and give
  the user its steps, in place of the push and browser steps. Empty, the skill is byte-identical to 0.4.0's
  (`{{!HANDOFF_TEMPLATE}}` lines).
- R19. Nothing SHALL ever run a hand-off template's text. It is for the human, as `MORNING_ACTIONS_TEMPLATE` is.
  `kit-info health` SHALL FAIL when the key names a file that doesn't exist.

### Interface and documentation
- R20. `lib/adapter.sh` SHALL have the three keys in `KA_KEYS`, and `kit_isolation` in `KA_FUNCTIONS`. ADAPTER.md SHALL
  document:
  - the keys, under "Pipeline templates" and "Reviews";
  - the function;
  - `kit-info isolation`, `kit-info specs-ignored` and `kit-status handoff`;
  - the derived template names of R22.
- R21. MIGRATION.md SHALL have `## New adapter keys` rows for the three keys and a `## New adapter.sh functions` line
  for `kit_isolation`, each marked `(0.5.0)`. The kit-info fixtures SHALL carry them, and a mock SHALL set each: the
  workspace mock `AGENT_ISOLATION=caller` with a `kit_isolation`, and the web mock a `HANDOFF_TEMPLATE` file. A mock
  value that would change a locked test's result goes in a scratch copy instead (as core-stamp-trust R25).
- R22. The templates SHALL test the new keys through derived names in `bin/kit-info`'s `is_derived` and
  `render_value`, as `WORKSPACE` is (`bin/kit-info:453-471`):
  - `AGENT_IN_WORKTREE`, set when `AGENT_ISOLATION=worktree`;
  - `AGENT_IN_PLACE`, set when it is `none`;
  - `AGENT_BY_PLACE`, set when it is `caller`;
  - `SPECS_UNTRACKED`, set when `SPECS_TRACKED=no`.
  An unknown `{{KEY}}` stays an error.
- R23. The `--help` ranges in AGENTS.md (`kit-info` `3,25`, `kit-status` `2,33`) SHALL change in the same commit as
  each header, so the locked `tests/test-release-files.sh` passes. It runs every range AGENTS.md names against
  `--help`.
- R24. The spec's CHANGELOG lines SHALL be in `docs/specs/core-pipeline-places/release-notes.md`. A test that checks
  them SHALL skip when `$CORE/docs/specs` is absent, printing `# SKIP` (release-0-4-0 brief 3).

### Every task
- R25. As core-config-trust R27 to R29: new test files only, mode 100755, `shellcheck -x -S style` clean from the repo
  root, no run of twelve digits, calling the core by path, on both mocks.
- R26. Locked files: no edit is expected. The planner lists every locked test each task must run unchanged, and in
  particular every `tests/test-pipeline-*.sh` and `tests/test-install-*.sh` that compares rendered files, and
  `tests/test-status-*.sh` for the kit-status verb list.

### Round 2's fixes (D-10 A, stage S5)
From S4's guard review round 2 (`docs/proposals/core-pipeline-places-review-s4-r2.md`, the verdict in
`.agent/review/ship/core-0-4-0-s4-core-pipeline-places-r2.md`, the repros in the main checkout's
`.agent/tmp/review-s4-r2/`). All apply only with `SPECS_TRACKED=no`.
- R27. `kc_specs_exclude` SHALL walk SPECS_DIR component by component, as the kernel resolves it. Every symlink on the
  way that lies inside the repo gets its own exclude line (no trailing slash), and the physical target, when it is
  inside the repo, gets `/<rel>/`. `kit-info specs-ignored` SHALL exit 0 only when git ignores every one of them, and
  the step SHALL print every line. This includes an absolute SPECS_DIR reached through a symlinked path to the repo.
  (Findings 1 and 2: `repro-specs-links.sh` D, E, F and G.)
- R28. For a SPECS_DIR that exists, the check SHALL ask `git check-ignore` about it without the trailing slash, so a
  `.gitignore` inside it doesn't match the directory itself. The slash stays when the path doesn't exist yet.
  (Finding 3: `repro-gitignore-inside.sh` I1 and I2.)
- R29. check-ignore SHALL read SPECS_DIR literally (`GIT_LITERAL_PATHSPECS=1`, or `./<path>`), and its refusal SHALL
  read as "not ignored". (Finding 4: `repro-specs-edges.sh` P.)
- R30. The in-place check before the implementer starts, in `skills/hawthorne/SKILL.md` and `skills/ship/SKILL.md`,
  SHALL require HEAD to be the test-writer's `test(<task>)` commit only when the test-writer just ran; otherwise the
  task's tests are committed at HEAD (a task whose plan says its tests are committed, and a resumed task). It stays
  one sentence naming `git status --porcelain`, empty, HEAD, `test(<task>)` and the implementer, as the locked
  `tests/test-pipeline-places-review-r1.sh` case 8 reads it. (Finding 6: `render-c.sh`.)
- R31. Finding 5 (a glob character in the printed line, a SPECS_DIR inside a submodule) fails closed and isn't fixed:
  `release-notes.md`'s Known limits SHALL name it, next to the CHANGELOG lines for R27-R30. With `SPECS_TRACKED=yes`
  every render and output stays as at S4's merge: `tests/fixtures/render-0.4.0.sha256` and every locked test pass
  unchanged.

## What changes, and what must not

Changes:
- `agents/test-writer.md`, `agents/implementer.md`, and every agent's spec-path line (R11);
- `skills/ship/SKILL.md`, `skills/hawthorne/SKILL.md`;
- `bin/kit-info` (`isolation`, health, derived names) and `bin/kit-status` (`handoff`);
- `lib/status/` (a `handoff.sh`), `lib/steps.sh` (the shared renderer, moved out of `lib/hawthorne/report.sh`), and
  `lib/hawthorne/run.sh` (init, R12-R13);
- `lib/adapter.sh`, ADAPTER.md, MIGRATION.md, the kit-info fixtures, the mocks (additions only), and new test files.

Must not change:
- any rendered file at the defaults (R2, R10, R18);
- the morning report's output (R17);
- the test guard's decisions (R7), the run's forbidden list, and any existing test file.

## Out of scope
- Parallel in-place tasks. In place is one task at a time.
- A kit-owned agent copy: the plan's D-2 generic names hold.
- Running a hand-off template's commands.
- C-27 (the plan's tier-2 pipeline templates item), unless a check-in pulls it in.

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved and brief 1 answered (before S4's prep) | 2026-11-28 |
| M2 | Every task done on S4's stage branch (S4, Saturday day) | 2026-11-28 |

The dates are the campaign's own schedule (D-4 A, as re-planned by D-10 A), not new ones.

## Assumptions
These are this spec's own choices, not the plan's. Say if one is wrong before approving.
- **A failing `kit_isolation` answers `none`** (R6), because in place can't lose the HEAD lock. A worktree can't build
  in a layout that needs in place, so the other failure is a broken build, not a weaker guard.
- **`caller` without `kit_isolation` is a health FAIL** (R8), not a silent `worktree`.
- **The derived names** (R22) are template-only, not adapter keys: `kit-info` doesn't list them, and an adapter that
  sets one is an unknown key.
- **`kit-status handoff` refuses an empty key** (R16) rather than printing ship's built-in steps. The built-in steps stay
  in the skill text, where they are today.
