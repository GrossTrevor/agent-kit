### D-?: tasks.md's five test-only tasks (T1, T3, T5, T7, T9) can't pass Hawthorne's per-task verify. Should each fold into the implementation id after it?   [blocks: S1 prep, T2, T4, T6, T8, T10]  [reversible: yes]
**Why it matters now:** Each test-only id commits a test that "fails until" the next id (tasks.md). Hawthorne runs a test-writer and then an implementer for every id, and records it done only after `agent-verify fast` passes on the ship branch (skills/hawthorne/SKILL.md, "The loop", steps 3-7). fast runs every `tests/test-*.sh` (tests/run.sh:7), so T1 parks and every later id parks behind it.
**Context:**
- core-install D-2, core-verify D-2 and capability-slots D-2: you chose "each id carries its own tests, then its code" each time. core-0.3.1 D-4 (pair branches) is still open, and works only with an interactive lead.
- fast takes about 30 min (journal, S4c: 1795 s), and a run does one task at a time.
**Options:**
  A. Fold: five ids, T2, T8, T4, T6 and T10. Each is a test-writer commit (`test(Tn)`) and then an implementer commit (`feat(Tn)`), with the odd id's test file and cases unchanged. That's five fast runs, and T4 and T6 become L.
  B. Keep ten ids, re-scoped so each carries its own tests and code. That's ten fast runs: about 10 h with the review, over the 8 h night.
  C. Keep tasks.md as written. T1 parks at its first verify.
  (Default if nobody decides: A, the plan as written.)
**Recommendation:** A, because it fits the night (about 7.3 h, plan.md "Night") and keeps tasks.md's ids for the code. Confidence: high.
  What would change it: a run that could verify a test id and its implementation together. If it turns out wrong: an L task retries. Splitting it then costs one more fast run.
**Timeline impact:** A: none. B: the check-in splits S1 into two nights, inside the 16 days. C: S1 fails, and is re-planned at the next check-in.
