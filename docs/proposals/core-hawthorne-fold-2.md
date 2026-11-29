### D-2: What does `hawthorne fold` do when the range holds task merges, as every worktree-mode ship branch does?   [blocks: core-hawthorne-fold T5, T6]  [reversible: yes]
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
