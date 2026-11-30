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

### D-2: Cut 0.6.0 now without core-enable-personal T8, or wait a night for it?   [blocks: release-0-6-0 T2, T3]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-30 by hawthorne · **Decided:** 2026-11-30
**Answer (user):** A, at S7's check-in, 2026-11-30: wait for T8. S7b runs core-enable-personal T8 and its full wrap-up (review, Codex, the extra round, verifier), then T2 and T3 (campaign D-18 A).
**Unblocked:** release-0-6-0 T2, T3
**Why it matters now:** release-0-6-0 D-1 A (decided by the user at S5b's check-in) says T2 and T3 park when core-enable-personal ends S7 with a task parked. T8 parked on D-3 (a fourth locked test), so the run parked the release rather than cut 0.6.0 without R4.
**Context:**
- core-enable-personal T2, T4 and T6 are done on `ship/core-0-4-0-s7-core-enable-personal`, each with `agent-verify fast` PASS. T8 is parked on D-3 (the user's 2-line edit to `tests/test-pipeline-skills.sh`). Its test is on `worktree-agent-a50cf0ef077c6e130` (cd3cbfe).
- core-enable-personal's wrap-up was partial. No reviewer, no Codex round, no C-13 extra round and no verifier have run on T2-T6 yet, and plan.md says those come before the release.
- release-0-6-0 T1 (the vendored-copy check) is done on `ship/core-0-4-0-s7-release-0-6-0`, stacked on core-enable-personal's ship branch. All 37 tests that read `docs/specs/` pass in a `git archive` copy without `docs/specs/`.
**Options:**
  A. Next night: the user applies D-3 A's edit at the check-in. T8 then runs, followed by core-enable-personal's full wrap-up (review, Codex, the extra round, verifier), then release T2 and T3. 0.6.0 ships with all of C-13.
  B. Cut 0.6.0 next night without T8 (R4 named as not shipped). It still needs core-enable-personal's review first.
  C. Defer: the release stays parked.
**Recommendation:** A, because it follows D-1 A and keeps the review ahead of the release. Confidence: high.
  What would change it: the user wanting 0.6.0 out before R4 is ready. If it turns out wrong: B is one night's release run.
**Timeline impact:** A and B: 0.6.0 moves one night (S7 becomes two nights). C: open-ended.
