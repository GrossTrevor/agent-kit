# Decisions — core-0-8-0-guard

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-8-0-guard`.

### D-1: Must the guard refuse a split key followed by `$'..'` with a confident end (`export PROTECTED_"TESTS"$'\075'=x`)?            [blocks: T4]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-13 by hawthorne · **Decided:** 2026-12-13
**Answer (user):** A, confirmed by the user at the 2026-12-13 check-in (decided by Hawthorne overnight): the R2 clause covers the split key before $'..'.
**Unblocked:** T4
**Answer (Hawthorne, review in the morning):** Option A. requirements R1 names the split key "in the line itself" and R2 applies under R1's conditions, so widening design §2's clause 4 to the split spelling is inside the spec and only tightens.
  To reverse: drop the split-spelling branch of the R2 clause in av_guard_struct (lib/verify/config.sh) and replace the three pinned split R2 lines and the generator's $'..' entries in a new test file, recording the gap as a known limit. (cost: one small code revert plus a new test file and a re-review of the guard; about an hour.)
**Why it matters now:** T4's new tests demand it. The sketch lets it through, and bash sets the key, so the implementer must go past design §2's R2 clause or the task parks.
**Context:**
- requirements.md R1 reads a split key's spelling "in the line itself"; R2 applies to "a guard key under R1's conditions" followed by `$'` with a confident end. Read that way, the split spelling is covered.
- design.md §2, clause 4, checks only "each occurrence of the key in s", so a split key is missed. t reads `PROTECTED_TESTS075=x`, and main's guard misses it too (not a loosening).
- Measured: on the sketch, 3 pinned R2 lines and 6 of 600 R1-property lines exit 0 (`$'\075'`, `$'\x3d'`), and bash sets the key on each.
**Options:**
  A. Keep the tests. The implementer widens clause 4 to the key's split spelling in s (quote marks or backslashes between its letters).
  B. Narrow the tests to design §2, and record the gap as a known limit plus a backlog follow-up. The bypass stays open.
**Recommendation:** A, because requirements win over design and the gap sets a guard key. Confidence: medium.
  What would change it: the widened clause failing a locked control.
  If it turns out wrong: the locked guard tests go red on T4's verify line; undo by dropping the widening and taking B.
**Timeline impact:** A: none expected (part of T4). B: none.
