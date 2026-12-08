### D-7: Should `kit-info tidy --script` remove a worktree that holds ignored files, such as `.agent/` notes?   [blocks: S2c merge]  [reversible: yes]
**Why it matters now:** the listing calls such a worktree clean, and `git worktree remove` deletes ignored files without `--force` (review-s2c.md, repro 6), so a note that exists only there is lost, unannounced.
**Context:**
- R1: dirty means holding "names ... git doesn't have" (requirements.md:59); the design's `git status --untracked-files=all` leaves ignored files out (design.md:30).
- This repo ignores `.agent/` (`.git/info/exclude`), where agents write reviews and evidence.
- Counting every ignored file would keep nearly every worktree with build output (a guess).
**Options:**
  A. Count ignored files under `.agent/` as dirty (`kept: dirty`). Keeps kit notes; one more status call per candidate; no locked test seems to pin it (a guess).
  B. Remove as now, with a known-limit line in release-notes.md. No code change.
  (C. defer — a run's default is B's line only.)
**Recommendation:** B because notes normally reach the ship branch or the main checkout's `.agent/`, and A guesses which ignored paths matter. Confidence: low.
  What would change it: agents keeping the only copy of evidence in a worktree's `.agent/`.
  If it turns out wrong: a missing note shows up at review; A is a few lines in lib/tidy.sh.
**Timeline impact:** none for B or C; A adds one small task.
