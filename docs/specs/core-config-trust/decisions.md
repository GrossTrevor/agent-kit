# Decisions — core-config-trust

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-config-trust`.

### D-1: tasks.md's five test-only tasks (T1, T3, T5, T7, T9) can't pass Hawthorne's per-task verify. Should each fold into the implementation id after it?   [blocks: S1 prep, T2, T4, T6, T8, T10]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-26 by planner · **Decided:** 2026-11-26
**Answer (user):** Option A: fold each test-only id into the implementation id after it: five ids, T2, T8, T4, T6 and T10, each a test(Tn) commit then a feat(Tn) commit; tasks.md's folded lines are marked to match.
**Unblocked:** S1 prep, T2, T8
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

### D-2: May you edit the locked tests/test-kit-hooks-health.sh:76 so the hooks may call kit_config_file and kit_test_globs as well as kit_list_repos?   [blocks: T4, T6, T10]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-26 by planner · **Decided:** 2026-11-26
**Answer (user):** Option A: tests/test-kit-hooks-health.sh:76 becomes grep -vxE 'ka_call (kit_list_repos|kit_config_file|kit_test_globs)' with its label updated, made in the same approved locked-test edit as campaign D-5 and D-6 and committed on main before S1. S1 exit 5's note names it as the one changed 0.3.2 test.
**Unblocked:** T4, T6, T10
**Why it matters now:** R1 and R16 have the hooks call both functions through `ka_call` (design §1, §3). The locked R41 check (tests/test-kit-hooks-health.sh:73-76) greps `hooks/kit-*.sh`, `lib/kit-common.sh`, `lib/kit-rules.sh` and the `lib/common.sh` functions they reach for `ka_call <name>`, and allows only `kit_list_repos`. T4's `ka_call kit_config_file` in `kc_trust` fails it, so tests/run.sh is red from T4 on.
**Context:**
- Campaign "Scope limits": a locked-test edit is yours, made at the check-in before the stage that needs it. `.agent/allow-test-edits` opens the lock (lib/kit-common.sh, `kit_test_edits_allowed`).
- S1 exit 5 and R25 say every 0.3.2 test passes "unchanged". This edit would be the one stated exception.
**Options:**
  A. Change line 76 to `grep -vxE 'ka_call (kit_list_repos|kit_config_file|kit_test_globs)'`, update its label, and commit it on main before S1. R41 still holds for every other function.
  B. Amend R1 and R16 so the hooks never call either function, and only the CLIs do. That drops exit criteria 2 and 4 for the hooks, and kits keep their own hook copies, which C-1 exists to end.
  (C. defer: T4, T6 and T10 park at their first fast, and T2 and T8 land.)
**Recommendation:** A, because it keeps R41's intent and only names the spec's two functions. Confidence: high.
  What would change it: wanting R41 kept word for word; then B. If it turns out wrong: revert one line.
**Timeline impact:** A: none, about 5 min at prep. B: none tonight, but 0.4.0 no longer unblocks the hooks deletions. C: C-1 and C-22 move to another night.
