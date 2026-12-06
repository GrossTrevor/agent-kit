### D-9: R22 escapes a glob in SPECS_DIR's exclude line, but a locked test pins the old known limit that the line still fails. How should that land?            [blocks: T21]  [reversible: yes]

**Why it matters now:** T21 is done but fails one locked case, so it can't merge until this is settled.

**Context:**
- `tests/test-pipeline-places-review-s4-r2.sh:281` (R31 B2, core-pipeline-places): with `SPECS_DIR=docs/sp[e]cs`, after the step `specs-ignored` "still exits 1 (fail-closed; a known limit)".
- R22 (G-11) closes that limit: the step now writes `/docs/sp\[e]cs/`, git ignores the real directory, and `specs-ignored` exits 0. T21's new test pins this, 260/260 (T21 implementer, 2026-12-02).
- Only `:281` conflicts. `:279`, before the step, still exits 1.
- R32 allows no other locked edit without the user. The user took A for the same kind of conflict in D-3, D-4 and D-6.
**Options:**
  A. A patch at U1's check-in: `docs/proposals/core-0-6-2-G-11-s4-r2-locked-edit.patch` changes `:281` to want exit 0. On a scratch copy with T21's code the file passes 243/243. T21 merges after U1.
  B. Leave glob escaping out of 0.6.2: B2 stays a known limit, and T21 drops the glob part, so its new test loses those cases.
  (C. defer: as B, and the glob part moves to 0.7.0.)
**Recommendation:** A because the locked case pins the exact defect R22 fixes, and the edit is one line. Confidence: high.
  What would change it: the user wanting the 0.5.0 tests kept byte-for-byte. Then B.
  If it turns out wrong: undoing it means reverting one line and T21's escape.
**Timeline impact:** A: T21 merges with the U1 batch, which M2 already waits on. B: none.
