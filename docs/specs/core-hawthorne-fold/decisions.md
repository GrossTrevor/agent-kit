# Decisions — core-hawthorne-fold

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-hawthorne-fold`.

### D-1: Is the new refusal of raw `git rebase` in runs on for every kit, or only with `RUN_FOLD_FIXUPS=on`?   [blocks: core-hawthorne-fold T3, T4; the campaign's Definition of done]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-29 by claude · **Decided:** 2026-11-29
**Answer (user):** A: raw rebase is refused in a run for every kit, named in CHANGELOG as a tightening and in campaign.md's Definition of done exceptions.
**Unblocked:** T4, the campaign's Definition of done
**Why it matters now:** T3's tests and T4's entry differ, and so does the campaign's list of default behaviour changes.
**Context:**
- Today a run refuses `git rebase` only on the base (`lib/hawthorne/policy.sh:166`), so an overlay rule can allow a
  raw rebase on a ship branch, past every check the fold makes (audit item 2).
- Repo D-3 A: "raw rebase refused in runs". campaign.md Scope limits allow exactly this change.
- The Definition of done lists the default-behaviour exceptions (C-19's floor, three locked edits). A refusal for every
  kit would join them; campaign.md changes, and you re-approve it.
- No locked test pins `git rebase` as allowed (grep of `tests/`, 2026-11-29).
**Options:**
  A. Every kit, named in CHANGELOG as a tightening, and added to the Definition of done's exceptions.
  B. Only with `RUN_FOLD_FIXUPS=on`. Defaults stay as 0.5.0, and kits that don't fold keep the hole.
  C. Defer: B.
**Recommendation:** A, because it only narrows, and C-19's D-1 A took the same line. Confidence: high.
  What would change it: a kit whose runs rebase on purpose.
  If it turns out wrong: such a run parks on the refusal; B is one condition in `policy.sh`.
**Timeline impact:** none for any option.

### D-2: What does `hawthorne fold` do when the range holds task merges, as every worktree-mode ship branch does?   [blocks: core-hawthorne-fold T5, T6]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-29 by claude · **Decided:** 2026-11-29
**Answer (user):** A: refuse a range with a merge commit and keep the fixups; the fold works in place, and a worktree run's report says why it didn't.
**Unblocked:** core-hawthorne-fold T5, T6
**Why it matters now:** it decides whether the fold works in this repo's own runs, or only in in-place ones.
**Context:**
- In worktree mode, each task is merged into the ship branch with `git merge --no-ff` (`skills/hawthorne/SKILL.md:133`),
  and the review fix round too (S4: "Merge review r1 fixes"). The task branches and their worktrees stay until the
  user's morning cleanup, and still hold every commit they merged.
- Repo D-3 A: refuse if another local ref holds a commit being rewritten. So in worktree mode that check refuses
  anyway, whatever we do about merges.
- In place (`AGENT_ISOLATION=none`, core-pipeline-places), tasks commit on the ship branch itself: a linear range.
- (guess) The work kit's D-9 runs are in place, since that is why C-6 exists. Please check.
**Options:**
  A. Refuse a range with a merge commit, and keep the fixups. The fold works in place; a worktree run's report says
     why it didn't. M, as specced.
  B. A, plus a morning verb: after the cleanup, the user runs `hawthorne fold <slug> --run <id>` from their shell,
     with `--rebase-merges`. About +1 task and a harder tree proof.
  C. Defer: A.
**Recommendation:** A, because it fails closed and the identical-tree proof stays simple. Confidence: medium.
  What would change it: the work kit's D-9 repos run in worktree mode.
  If it turns out wrong: the fixups stay unfolded there; B can come in 0.6.1.
**Timeline impact:** A none. B: about 1 h more in S6.
