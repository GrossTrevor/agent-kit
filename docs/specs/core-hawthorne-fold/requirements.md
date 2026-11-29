# core-hawthorne-fold: a run folds its own fixup commits, under rules the script holds

Piece f of campaign core-0-4-0 (stage S6), shipping in 0.6.0. Plan item C-9 of `~/kits/core-0.4.0-plan.md`, with its
flags F-1 (the one deliberate relaxation of a run rule) and F-16 (the both-sides cases go in a new test file), as repo
D-3 A took it: the plan's checks plus the audit's four additions (`~/kits/core-0.4.0-audit/audit.md`, items 2 and 3).
Neither file ships; this spec carries what the work needs. It builds on cuts 1 and 2 (0.4.0, 0.5.0) as merged.

**Status:** draft, written in a linked worktree on 2026-11-29 while S5 ran, for the user's approval before S6's prep.

**Open decisions** (briefs in `docs/proposals/`, filed at the check-in):
- `core-hawthorne-fold-1.md`: is the new refusal of raw `git rebase` in runs on for every kit, or only with
  `RUN_FOLD_FIXUPS=on`? (blocks T3, T4; the campaign's Definition of done names its exceptions.) Written to its
  recommendation, A: every kit.
- `core-hawthorne-fold-2.md`: what does the fold do with a range that holds task merges, which every worktree-mode ship
  branch has? (blocks T5, T6.) Written to its recommendation, A: refuse, keep the fixups.

**Already decided:** repo D-3 A (the verb, opt-in, the four additions, one more review round); campaign D-1 A (piece f
of 0.6.0, in S6) and D-4 A. Campaign Scope limits allow exactly this change to what a run may never do.

## Context

**The problem.** A run's review fix round commits fixes as new commits on top of the work they fix. The work kit's
overnight flow (its v5 D-1) folds them into the commits they fix before the morning, so the user reviews one clean
series. The kit does that with its own Hawthorne, skipping hooks and rewriting history, which the core forbids
(`lib/hawthorne/policy.sh:62-63`). The core has no safe way to do it.

**What the audit found in the plan** (repo D-3's context, read in the code on 2026-11-23, re-read 2026-11-29):
- Raw `git rebase` is refused only on the base (`policy.sh:166`, `hw_touches_base`). An overlay rule could allow a raw
  rebase on a ship branch today, which would bypass every check below. `--amend`, `--no-verify` and `core.hooksPath`
  are refused everywhere (`policy.sh:62-63`).
- A run records the base's sha (`run.sh`, `base_sha`), not where each ship branch started, so "only this night's
  commits" has nothing to stand on.
- Task branches and worktrees that still hold a rewritten commit bring the old commits back at the next merge.
- Non-interactive `--autosquash` needs git 2.44; the work machine has 2.43. This machine has 2.53.
- A rebase doesn't run `pre-commit`. The identical-tree check is what makes the fold safe.

**Who uses it:** a run's lead (the verb), the user (the morning report, and the undo), and kits that opt in.

**Why now:** the work kit's Hawthorne switch (its D-9) waits on it.

## Requirements

### The key and the verb
- R1. THE core SHALL have an adapter key `RUN_FOLD_FIXUPS`, `off` (the default) or `on`. `kit-info health` SHALL FAIL
  for any other value.
- R2. THE core SHALL have a verb `hawthorne fold <slug> [--repo <r>]`, run by the lead from the main checkout.
  WHILE `RUN_FOLD_FIXUPS` is `off` it SHALL refuse with exit 2 and change nothing.
- R3. WHEN `RUN_FOLD_FIXUPS=on` THE run's overlay SHALL carry `Bash(hawthorne fold *)` among the lead's rules
  (`hw_needed`), and the dry run SHALL list it. With `off`, the overlay SHALL be as in 0.5.0.

### Where it may fold
- R4. THE fold SHALL refuse, with exit 3 and the reason, and change nothing, WHEN any of these holds in a repo:
  - the branch isn't the spec's ship branch as the run file names it, or isn't checked out in that repo's main
    checkout, or is the base (`hw_touches_base`);
  - the tree isn't clean (`hw_tree_dirty`), or a rebase, merge or cherry-pick is in progress;
  - the run recorded no start for that branch in that repo (R5);
  - a commit in the range is reachable from any ref other than the ship branch itself: `refs/remotes/*`, another
    `refs/heads/*`, `refs/tags/*`, `refs/stash`, or any worktree's HEAD (`git worktree list --porcelain`);
  - the range holds a merge commit (brief 2 A);
  - the range holds a `squash!` or `amend!` commit, or a `fixup!` commit whose target subject isn't exactly one
    commit in the range.
  The range is `<recorded start>..<ship>`. A range with no `fixup!` commit SHALL exit 0, print "nothing to fold", and
  record nothing.
- R5. WHEN `hawthorne task <slug> <id> start` runs for a spec whose ship branch has no recorded start in a repo THE run
  file SHALL record one: the ship branch's sha if the branch exists, else the sha of `from` (when `next` gives one), else
  the base's. A run that continues a branch from an earlier night records its own start, so the earlier nights'
  commits are never rewritten. In a workspace it SHALL record one start a repo.

### How it folds
- R6. THE fold SHALL be `git rebase -i --autosquash <start>` with `GIT_SEQUENCE_EDITOR=:` and `GIT_EDITOR=:`, which
  works on git 2.43. It SHALL never use the non-interactive `--autosquash` form, `--no-verify`, `core.hooksPath`,
  `--exec` or `--rebase-merges`.
- R7. [PROPERTY] WHEN the fold finishes THE ship branch's tree (`git rev-parse <ship>^{tree}`) SHALL be byte-identical
  to the tree before it, and no `fixup!` subject SHALL remain in the range. Otherwise THE fold SHALL reset the branch to
  the recorded pre-fold sha, exit 3, and report the difference.
- R8. WHEN the rebase stops for any reason (a conflict, an error) THE fold SHALL run `git rebase --abort`, reset the
  branch to the pre-fold sha, confirm the branch and tree are back as they were, exit 3 and report. The fixups stay.
- R9. In a workspace THE fold SHALL run in each repo whose ship branch has a `fixup!` commit in its range, or only in
  `--repo <r>`. Each repo folds on its own: a refusal in one repo leaves that repo unfolded and is reported, and the
  others stand, each tree-identical.

### What it records
- R10. Every fold that changes a branch SHALL be recorded in the run file, under the spec: the repo, the branch, the
  recorded start, the before and after shas, the number of fixups folded, the time. A refusal SHALL be recorded with
  its reason. The run's Markdown SHALL show both.
- R11. THE morning report SHALL list, under the spec, each fold's before and after shas and a numbered step that undoes
  it (the branch back to the before sha), in the copy-ready step format, and each refusal with its reason. A run with
  no fold SHALL render the report byte-identical to 0.5.0's.

### What a run may never do
- R12. THE run's forbidden list SHALL refuse raw `git rebase` in command position, in any repo and on any branch, with
  the reason "rewriting history (use hawthorne fold)". Under brief 1 A this holds for every kit; under B, only with
  `RUN_FOLD_FIXUPS=on`.
- R13. [PROPERTY] The change SHALL only add to what a run may never do. `--amend`, `--no-verify`, `core.hooksPath`,
  push, pull and every other entry SHALL still be refused, and a commit message or file text that merely mentions
  `git rebase` SHALL still pass (`HW_C`'s command position). `hawthorne lint-overlay` SHALL refuse an overlay that allows
  `git rebase`.
- R14. The both-sides cases SHALL go in a new test file, `tests/test-contract-fold.sh`, on both mock kits (plan F-16).
  `tests/test-contract.sh` stays as it is.

### The skill
- R15. WHEN `RUN_FOLD_FIXUPS=on` THE rendered `skills/hawthorne/SKILL.md` SHALL tell the lead to:
  - have the review fix round commit each fix as `fixup! <subject of the commit it fixes>`;
  - run `hawthorne fold <spec>` after the last fix round and before the verifier, so the evidence names the folded shas;
  - on exit 3, keep the fixups, say so in the evidence, and carry on: a refused fold is not a park.
  With `off`, the rendered file SHALL be byte-identical to 0.5.0's. The condition is a derived name in `bin/kit-info`'s
  `is_derived` (`FOLD_FIXUPS`, set only for `on`).

### Interface and documentation
- R16. `lib/adapter.sh` SHALL have `RUN_FOLD_FIXUPS` in `KA_KEYS`. ADAPTER.md ("A run's overlay") documents the key,
  the verb, R4's refusals and R11's undo. MIGRATION.md has a `## New adapter keys` row marked `(0.6.0)`. The fixtures
  carry it. A mock sets it: at its default where `on` would change a locked test's result, with `on` in scratch copies.
- R17. `bin/hawthorne`'s header and its `--help` range in AGENTS.md (`2,29` today) SHALL change in the same commit.
- R18. The spec's CHANGELOG lines SHALL be in `docs/specs/core-hawthorne-fold/release-notes.md`, naming R12's refusal
  as a tightening (for every kit under brief 1 A) and the fold as opt-in. A test that reads them skips without
  `docs/specs/`.

### Every task
- R19. As core-config-trust R27 to R29: new test files only, mode 100755, `shellcheck -x -S style` clean from the repo
  root, no run of twelve digits, calling the core by path, on both mocks.
- R20. Locked files: no edit is expected. The planner lists, for each task, the locked tests it must run unchanged, in
  particular `tests/test-contract.sh`, every `tests/test-hawthorne-*.sh` (the overlay's rule list, the dry run, the
  report fixture), `tests/test-moab.sh` and `tests/fixtures/render-0.4.0.sha256` (as S5 left it).

## What changes, and what must not

Changes:
- `lib/hawthorne/run.sh` (the verb, the start record), `lib/hawthorne/policy.sh` (one forbidden entry),
  `lib/hawthorne/overlay.sh` (`hw_needed`), `lib/hawthorne/report.sh`, `bin/hawthorne`;
- `skills/hawthorne/SKILL.md`;
- `lib/adapter.sh`, `bin/kit-info` (health, the derived name), ADAPTER.md, MIGRATION.md, AGENTS.md (the help range),
  the fixtures, the mocks (additions only), and new test files.

Must not change:
- the overlay, the renders and the morning report with `RUN_FOLD_FIXUPS=off`;
- any other forbidden entry, or `hw_touches_base`;
- any existing test file.

## Out of scope
- Folding outside a run, or by the user (repo D-3's option B).
- `squash!` and `amend!` commits (R4 refuses them).
- Rebasing onto a new base, or any rebase but the fold.
- Plan C-31 to C-34 (tier 2; the audit's "Later").

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved and briefs 1 and 2 answered (before S6's prep) | 2026-11-29 |
| M2 | Every task done on S6's stage branch (S6, Sunday by day) | 2026-11-29 |

The dates are the campaign's own schedule (D-4 A, as re-planned), not new ones.

## Assumptions
- **A worktree-mode run's ship branch always holds task merges**, and the task branches hold the commits they merged,
  so R4 refuses the fold there until the user's morning cleanup removes them (brief 2). The fold is for in-place
  tasks (`AGENT_ISOLATION=none`, or `caller`'s in-place repos). (guess, from S4's ship branch history; the planner
  confirms it on a mock run.)
- **git 2.43 is covered by the command's shape**, not by running 2.43 here: the test records git's argv through a
  wrapper first on PATH and checks R6's form. This machine has 2.53.
- **The verify stamp is tree-based**, so a tree-identical fold keeps it valid. The planner confirms this against
  `lib/verify/` (frozen) before T6.
