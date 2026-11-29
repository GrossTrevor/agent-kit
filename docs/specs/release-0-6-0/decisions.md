# Decisions — release-0-6-0

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide release-0-6-0`.

### D-1: If core-enable-personal ends S7 with a task parked, or a confirmed finding that fails open against main, does release 0.6.0 still run?   [blocks: release-0-6-0 T2, T3 (only in that case)]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-29 by planner · **Decided:** 2026-11-29
**Answer (user):** A, at S5b's check-in, 2026-11-29: a parked task or a fail-open finding parks T2 and T3; any other open finding is a 0.6.0 known limit, and the release runs.
**Unblocked:** release-0-6-0 T2, T3 (only in that case)
**Why it matters now:** S7 is the campaign's last run, so a release that parks moves 0.6.0 past the deadline. The run
can't choose: Delegation neither allows nor parks this, and 0.5.0's answer (wait) came at a check-in after its run
parked.
**Context:**
- release-0-5-0 D-1 A: T2 and T3 waited for the floor's fixes, which cost a stage (S5b; campaign D-14 A).
- Campaign D-13 A: only a finding that fails open against main gets a fix; anything else is a known limit.
- S7 exit criterion 5 accepts a confirmed finding "filed as a brief"; criterion 1 needs every task done.
- R9: the tarball is built once; make-release won't overwrite without `--force`.
**Options:**
  A. A parked task or a fail-open finding parks T2 and T3; any other open finding is a 0.6.0 known limit, and the
     release runs.
  B. The release always runs; everything open is a known limit, and the evidence says NOT READY.
  C. Defer: park T2 and T3 on any open finding or parked task, as 0.5.0 did.
**Recommendation:** A, because it follows D-13 A and never ships a looser guard. Confidence: medium.
  What would change it: wanting a tarball every night regardless.
  If it turns out wrong: a needless park, about 1 h later; or a stale tarball the user rebuilds.
**Timeline impact:** A: none unless a fail-open finding stays open (then 0.6.0 moves one run, as S5b). B: none.
C: any open finding moves 0.6.0 one run.
