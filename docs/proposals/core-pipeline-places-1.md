### D-1: With SPECS_TRACKED=no, what do /ship and hawthorne init do when a repo's SPECS_DIR is inside it but not ignored by git?   [blocks: core-pipeline-places T6, T7]  [reversible: yes]
**Why it matters now:** T6's tests and T7's code are written to one answer. A personal spec that git can see either
fails the clean-tree check or gets committed, which is what C-7 is meant to prevent.
**Context:**
- `hw_tree_dirty` counts untracked files (`lib/hawthorne/run.sh:129-137`, `--untracked-files=all`), so an unignored
  spec makes the tree dirty and init refuses with a confusing reason.
- The ship skill's step 1 needs `git status` clean (`skills/ship/SKILL.md:11-15`).
- `.git/info/exclude` is per clone and untracked, which is how this repo keeps `.kit/verify.env` out of git (core-0-4-0
  D-7's context).
- Plan C-7 says "a clean tree is still required per repo".
**Options:**
  A. Stop with a numbered step that adds `<SPECS_DIR>/` to that repo's `.git/info/exclude`. A new
     `kit-info specs-ignored` checks it (R12).
  B. Ignore spec paths in the clean-tree check when `SPECS_TRACKED=no`. No user step, but a `git add -A` can still
     commit them.
  C. Defer: say nothing, and the user finds out at init's refusal.
**Recommendation:** A, because it keeps the clean-tree rule whole and the fix is one line the user can see.
Confidence: medium.
  What would change it: the work kit's specs living outside every repo (then the check is always true).
  If it turns out wrong: drop the check, one function.
**Timeline impact:** none for any option; A adds about 10 min to T7.
