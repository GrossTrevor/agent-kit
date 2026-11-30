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

### D-3: Do H1 and H3 (the fold misreads a worktree's own refs) get a fix round 3 before S6 merges, or ship as a 0.6.0 known limit?            [blocks: S6's merge, exit criterion 5, the verifier]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-29 by reviewer · **Decided:** 2026-11-29
**Answer (user):** A, at S6's check-in, 2026-11-29: fix round 3 before S6's work ships: the gitdir back-pointer candidate, a new tests/test-hawthorne-fold-review-r3.sh, then its own review; runs as S6b (core-0-4-0 D-16 A).
**Unblocked:** S6's merge, exit criterion 5, the verifier
**Why it matters now:** both fail open against main (8d2bc36): `hawthorne fold` exits 0 and rewrites a commit a
linked worktree's own `refs/worktree` ref holds. Plan step 5 capped fix rounds at 2, so a third needs you.
**Context:**
- H1: a worktree whose `.git` file points at another gitdir passes fix round 2's `--show-toplevel` check
  (`lib/hawthorne/run.sh:898-901`). Repro `.agent/tmp/review-s6-r2b/repro.sh`, both mocks.
- H3: the same with an intact worktree when the fold runs with `GIT_DIR` set, a prefix the run's guard allows
  (`repro-gitdir.sh`). Found by Codex.
- Both need a deliberate act, the class of G4, which fix round 2 fixed (review-s6-r2.md).
- A two-line candidate (`candidate-fix.sh`, a gitdir back-pointer check) closes both on a scratch copy; fold tests pass.
- Campaign D-13 A: a finding that fails open against main gets a fix.
**Options:**
  A. Fix round 3: the candidate, a new `tests/test-hawthorne-fold-review-r3.sh`, then its own review (AGENTS.md).
     Fails closed; more spellings may turn up.
  B. Ship with the known limit worded in review-s6-r2b.md: no code change, a fail-open stays in 0.6.0.
  C. Defer: S6 stays unmerged and exit criterion 5 open.
**Recommendation:** A, because G4 was fixed under the same rule and the fix is small and fails closed. Confidence: medium.
  What would change it: ruling a hand-edited `.git` file or a `GIT_DIR` prefix outside the run's model (as G3), then B.
  If it turns out wrong: a later review finds another spelling; undo is a revert.
**Timeline impact:** A: about 1 h before S6 merges (fix, its own review, verifier). B: none. C: S6 and 0.6.0 wait.

### D-4: Does round 5's R5-1 to R5-3 get a tightening fix round tonight, past the plan's cap after round 4?            [blocks: core-hawthorne-fold wrap-up (S6b exit 3)]  [reversible: yes]
**Status:** decided-by-hawthorne · **Raised:** 2026-11-30 by hawthorne · **Decided:** 2026-11-30
**Answer (Hawthorne, review in the morning):** Option A. it only tightens (R5-1 and R5-2 are refused on main, R5-3 too after the fix), keeps R4-1 to R4-4 closed, and the candidate passes every fold suite.
  To reverse: git revert -m 1 the fix-round 5 merge commit on ship/core-0-4-0-s6b-core-hawthorne-fold, which leaves the round 4 fix as it was. (cost: one revert commit and tests/test-hawthorne-fold-review-r5.sh left failing until it is also reverted; about 10 minutes.)
**Unblocked:** core-hawthorne-fold wrap-up (S6b exit 3)
**Why it matters now:** the round 4 fix (merged on the S6b ship branch) closed R4-1 to R4-4 but opened R5-1 (an admin dir named `..hold` is skipped by the glob) and R5-2 (`SHELLOPTS=noglob` leaves the glob literal, so no worktree is read). Main 9f69615 and the T10-only state refuse both, so as it stands the branch fails open on two layouts main refuses.
**Context:** plan.md S6b step 3 caps fixes at round 4's fix plus its own review, the rest filed in docs/proposals/core-hawthorne-fold-review-s6b.md. docs/proposals/core-hawthorne-fold-review-s6b-r5.md: R5-1, R5-2 (introduced by the round 4 fix), R5-3 (chmod 0311 on worktrees/, fails open on main too), R5-4 (an orphan worktree falsely refused), R5-5 to R5-7 (known limits). The run file's Delegation, may decide: "how a review finding that only tightens is fixed". S5b precedent: three tightening fix rounds decided by the run (core-status-people D-13 A, D-5 A, D-6 A). Candidate: .agent/tmp/review-s6b-r5/candidate-held.sh (find -print0 listing, a readability check, and an unborn-HEAD rule).
**Options:**
  A. One more fix round for R5-1, R5-2 and R5-3 only (the find listing and the readability check), tests in a new tests/test-hawthorne-fold-review-r5.sh, then a narrow own review of those lines; R5-4 (it would make the fold accept a layout it refuses now), R5-5 to R5-7 and anything round 6 finds go into the brief and release-notes.md. About 45 min.
  B. Revert the round 4 fix (back to T10 only): R5-1 and R5-2 are gone, R4-1 to R4-4 stay open as on main and go into the brief. About 15 min.
  C. Defer: stop at round 5 and file everything; the branch is left failing open on R5-1 and R5-2 against main, the verifier says NOT READY.
**Recommendation:** A because it only tightens, keeps R4-1 to R4-4 closed, and the change is a few lines the candidate already passes every fold suite with. Confidence: high.
  What would change it: round 6 finding that the find listing itself fails open; then B. If it turns out wrong: round 6 or the check-in sees it; undo by reverting the fix-round merge commit.
**Timeline impact:** A: about 45 min more tonight (the run is about 1.6 h in, S6b's estimate 2.3 h); B: 15 min; C: none tonight, a fix stage later.
