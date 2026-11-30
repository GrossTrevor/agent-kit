# core-hawthorne-fold, S6b: what's left after review rounds 4 to 6 (plan.md S6b step 3)

S6b's cap is reached (D-4 A: round 5's fix and this narrow review of it). No fix round is left tonight, so the open
items are listed here with their status, and one decision goes to the check-in. Sources: the round reviews
`docs/proposals/core-hawthorne-fold-review-s6b-r4.md`, `-r5.md` and `-r6.md`, and their repros in the main checkout's
`.agent/tmp/review-s6b-r4/`, `-r5/` and `-r6/`.

## Findings from rounds 4 to 6

- R4-1 to R4-4: closed by fix round 4. Round 4's repros are refused on HEAD (`review-s6b-r6/rerun.sh`).
- R4-5: closed. Round 5 dropped the remedy line, and relative-path worktrees fold (r4 `repro2.sh` relative).
- R5-1 to R5-3: closed by fix round 5. dotdot, noglob and unreadable are refused on HEAD.
- R5-4 (an orphan worktree is refused): a known limit in release-notes.md, verified (repro5 orphan, both mocks).
- R5-5 (the fold's repo is itself a linked worktree, so it is always refused): a known limit in release-notes.md,
  verified (repro5 linked).
- R5-6 (forged objects hide a holder): a known limit in release-notes.md. Its "packs, commit-graph, alternate store"
  part is now tested at the read level on git 2.53 (`probe-store.sh`).
- R5-7 (the locked r4 suite bails on a git without `--relative-paths`): needs a decision (D-5).
- R6-1 (fails open against main: an unlinked temp file in `hw_fold_held` reads as "nothing holds"): introduced by fix
  round 5. Needs a decision (D-5).
- R6-2 (the dirty check's temp file can be raced the same way, and the fold's reset then discards an uncommitted
  edit): already on main. Needs a decision (D-5).
- R6-3 (the noglob known-limit line is too broad): needs a one-line rewording, in D-5 A.
- R6-4 (the fold trusts PATH and exported functions; it fails open on main too, via a fake `git`): needs a new
  known-limit line, in D-5 A or B.

## Decision for the check-in

D-5 is the next free id in `docs/specs/core-hawthorne-fold/decisions.md` (D-4 is the last). `kit-status decision add`
assigns the real id when the lead files this brief.

### D-5: Do R6-1, R6-2 and R5-7 get a short fix stage before release-0-6-0, or ship as 0.6.0 known limits?            [blocks: S6b merge (exit 3, the verifier), release-0-6-0]  [reversible: yes]
**Why it matters now:** fix round 5 left the branch failing open on one layout that main refuses (R6-1). Under the plan,
the verifier can't call S6b READY until that is fixed or accepted. R5-7 needs an edit to a locked test, which only you
can approve.
**Context:**
- R6-1: HEAD folds 8 of 8, main refuses 8 of 8 (`run6-race-n.sh`). It needs a concurrent process that deletes the
  fold's temp files.
- R6-2: the same pattern in `hw_repo_dirty`, already on main. It loses an uncommitted edit 3 of 3 (`run6-racedirty.sh`).
- A 5-line candidate fix for R6-1 (a process substitution with a find-exit sentinel) passes every fold suite and repro
  (`candidate-fix.sh`).
- R5-7: `tests/test-hawthorne-fold-review-r4.sh:311` bails. It is locked (D-1, R45). The fold supports git 2.38 and
  later (ADAPTER.md:318). That `--relative-paths` arrived in git 2.48 is from memory, not read.
- R6-3 and R6-4 are doc lines.
**Options:**
  A. A fix stage of about 1 h before release-0-6-0. It fixes R6-1 and R6-2 with the candidate's sentinel read, with
     tests in a new r6 file, then a narrow review. It also rewords R6-3 and adds R6-4's line. You approve a one-line
     gate in the r4 suite that skips its relative case when git lacks the option. Nothing is left failing open
     against main.
  B. Ship as is, with known-limit lines for R6-1, R6-2, R6-4 and R5-7 (the r4 suite needs git 2.48 or later). No time
     cost. The release folds under a racing deleter where main refuses.
  C. Defer: S6b stays unmerged, the verifier reports NOT READY, and the release waits.
**Recommendation:** A. R6-1 is a fail-open that tonight's fix round introduced. Its fix is small and already tested,
and R6-2 is the same fix. Confidence: medium.
  What would change it: if you count a concurrent process in TMPDIR as outside the fold's threat model, as the
  checkout already is, then B.
  If it turns out wrong: A's review would find the fix itself fails open. Undo by reverting the fix-stage merge.
**Timeline impact:** A: release-0-6-0 moves by about 1 h, or a night if S7 is already planned full. B: none. C: the
release waits until this is decided.
