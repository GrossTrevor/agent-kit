# core-hawthorne-fold: what S6's last review round leaves for the morning check-in

From `docs/specs/core-hawthorne-fold/review-s6-r2b.md` (fix round 2's own review, at `4220c30`). For the lead to file
with `kit-status decision add core-hawthorne-fold --file <this brief> --by reviewer`; kit-status assigns the id.
The check-in must decide D-<n> below. H2 (low, a known limit) can safely take the default and needs no decision.

### D-<n>: Do H1 and H3 (the fold misreads a worktree's own refs) get a fix round 3 before S6 merges, or ship as a 0.6.0 known limit?            [blocks: S6's merge, exit criterion 5, the verifier]  [reversible: yes]
**Why it matters now:** both fail open against main (8d2bc36): `hawthorne fold` exits 0 and rewrites a commit that a
linked worktree's own `refs/worktree` ref holds. Plan step 5 capped the fix rounds at fix round 2, so a third needs you.
**Context:**
- H1: a worktree whose `.git` file points at another worktree's gitdir, or the main one, passes fix round 2's
  `--show-toplevel` check (`lib/hawthorne/run.sh:898-901`). Repro `.agent/tmp/review-s6-r2b/repro.sh`, both mocks.
- H3: the same with an intact worktree when the fold runs with `GIT_DIR` set; the run's guard allows that prefix
  (`repro-gitdir.sh`, `guard-cmds.txt`). Found by Codex.
- Both need a deliberate act, the same class as G4, which fix round 2 fixed (review-s6-r2.md).
- A two-line candidate (`candidate-fix.sh`) closes both on a scratch copy, and the fold tests still pass there.
**Options:**
  A. Fix round 3: the candidate plus a new `tests/test-hawthorne-fold-review-r3.sh`, then its own review (AGENTS.md).
     It fails closed; the risk is more spellings turning up.
  B. Ship with the known limit worded in review-s6-r2b.md. No code change, but a fail-open stays in 0.6.0.
  C. Defer: S6 stays unmerged and exit criterion 5 open until someone picks A or B.
**Recommendation:** A, because G4 was fixed under the same rule and the fix is small and fails closed. Confidence:
medium. What would change it: if you rule a hand-edited `.git` file or a `GIT_DIR` prefix outside the run's model, as
G3's "another process" was, then B. If it turns out wrong: a later review finds another spelling; undo is a revert.
**Timeline impact:** A: S6's merge moves about 1 h of a night (fix 30 min, its own review 20 min, verifier). B: none.
C: S6 and the 0.6.0 release wait.
