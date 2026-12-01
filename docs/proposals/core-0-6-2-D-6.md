### D-<n>: R18 wants 99 for D2, D4 and D5, but locked tests pin their current answers (R32). How should G-7 land?            [blocks: T12]  [reversible: yes]
**Why it matters now:** if T12 closes D2, D4 or D5, two locked files fail. T12 can't pass its own verify line as specced.
**Context:**
- `tests/test-config-trusted-review-s2d.sh:258-263` and `-s2d-r1.sh:296-301` require exactly 3, 127 and 0 for D2, D4 and D5. The S3, F4 and CX2 rows pin related CHANGELOG shapes the same way (s2d `:169,:297`; s2d-r1 `:205,:318-320,:356`).
- R32 and "Must not change" allow no locked edit besides G-12's. D-3 asks the same for G-4.
- `tests/test-config-trusted-review-0-6-2.sh` (T11's file) expects 99 for L1-L4, which no locked test pins. It pins the rows above to their current answer or 99.
**Options:**
  A. Add a locked edit at U1's check-in: T17 also writes a patch for these rows, and T12's D-shape fix moves after T18. Costs one more patch and another new test file.
  B. Narrow R18 so D2, D4, D5 and the pinned shapes stay known limits in ADAPTER.md, and T12 closes L1-L4 only.
  (C. defer: same as B for 0.6.2.)
**Recommendation:** A, because the check-in happens anyway and R18 names D2, D4 and D5. Confidence: medium.
  What would change it: no check-in before 2026-12-05, or a fix that needs a parser. Then take B.
  If it turns out wrong: the patched rows fail on T12's branch. That costs one more check-in, or falling back to B.
**Timeline impact:** A: T12's second half lands after the check-in, with T18. B and C: none.
