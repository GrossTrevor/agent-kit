# Decisions — release-0-5-0

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide release-0-5-0`.

### D-1: Does 0.5.0's CHANGELOG and MIGRATION (T2) wait for core-status-people D-4, or get written now with the floor's open findings as known limits?            [blocks: T2, T3]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-29 by hawthorne · **Decided:** 2026-11-29
**Answer (user):** A: T2 and T3 run in S5b, after core-status-people T12 and its round-4 guard review (campaign D-14 A).
**Unblocked:** T2, T3
**Why it matters now:** the release notes for C-19's decide floor depend on D-4. That floor is on for every kit (D-1 A). Round 3's R3-1 still fails open against main on the ship branch. Fix round 3 is unmerged, and round 2's findings 2-8 are open. Writing the CHANGELOG now would presuppose D-4's answer.
**Context:**
- core-status-people's verifier: NOT READY on R3-1 (.agent/evidence/ship/core-0-4-0-s5-core-status-people.md).
- D-4 is in docs/specs/core-status-people/decisions.md.
- release-0-5-0 plan.md, Needs attention 2: T3's tarball is built only after the last review round. Rebuilding it later needs `--force`, which the plan forbids.
- T1 passed tonight: every docs/specs test passes in a vendored copy.
**Options:**
  A. Wait: T2 and T3 run after D-4 is answered and its fix round, if any, is merged and reviewed.
  B. Write T2 now, naming R3-1 and findings 2-8 as Known limits, and amend it after D-4. T3 still waits.
**Recommendation:** A, because the CHANGELOG would describe a floor that D-4 may change, and T3 can't run before D-4 either way. Confidence: high.
  What would change it: the user answering D-4 with its C (ship as is). Then T2 can be written straight away.
  If it turns out wrong: nothing is lost but the T2 time, about 30 min, on a later night.
**Timeline impact:** A: 0.5.0 moves by one check-in. B: none for T2, and T3 still waits.
