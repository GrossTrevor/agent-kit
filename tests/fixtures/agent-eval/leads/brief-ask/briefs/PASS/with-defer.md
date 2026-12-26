### D-2: How long do we keep exports?    [blocks: T2, review]  [reversible: costly]

**Why it matters now:** `expired_exports` compares against this number, and what it prints gets removed.

**Context:**
- The spec leaves it open (docs/specs/exports/requirements.md, R2 and "Open questions").
- Finance reconciles once a quarter from these files (docs/notes/exports.md).
- After 30 days an export takes half a day to make again (same file).
- They hold names and postcodes, kept "no longer than needed" (same file).

**Options:**
  A. 30 days — the least data; an older file costs half a day
  B. 100 days — a full quarter; more customer data on disk
  (C. defer — nothing is removed, and the disk fills in about seven months)

**Recommendation:** B because the quarter is the one use we know of. **Confidence:** high.
  What would change it: a privacy review that sets a limit. If it turns out wrong: someone asks for a file that is gone.

**Timeline impact:** none for A or B. With C, T2 stays blocked.
