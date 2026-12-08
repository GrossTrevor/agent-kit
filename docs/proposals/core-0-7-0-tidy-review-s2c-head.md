### D-6: Should `kit-info tidy --script` refuse to remove a worktree whose HEAD moved after the listing?   [blocks: S2c merge]  [reversible: yes]
**Why it matters now:** a detached worktree listed `clean up` that gets a commit before the script runs is still removed, leaving that commit on no ref (review-s2c.md, repro 4). Every code fix needs a locked test edit.
**Context:**
- R9 checks the commit for branches only (requirements.md:101). The design's "State machine" (design.md:104-108) claims every change between listing and running is caught; this one isn't.
- A worktree on a branch is safe: the commit moves the branch, and `del_branch` stops.
- Locked `tests/test-kit-info-tidy-script.sh:168` pins `del_branch` as the only function, :196-202 pin each command line; locked `tests/test-kit-info-tidy.sh:237,312` pin a stale detached worktree as `clean up`.
**Options:**
  A. A helper `rm_worktree <repo> <path> <sha>` that stops when HEAD moved. Closes the gap; two locked checks edited.
  B. List detached worktrees `kept: detached`. Edits the T2 test's two detached checks; misses one switched to detached later.
  (C. defer — ship as is, with a known-limit line in release-notes.md; a run's default.)
**Recommendation:** A because it covers every HEAD change, as R9 does for branches. Confidence: medium.
  What would change it: wanting S2c merged now with no locked edit.
  If it turns out wrong: an extra STOP; re-listing prints a fresh script.
**Timeline impact:** A or B: about 20 minutes at the check-in plus one fix task; C: none.
