# Decisions — invoices

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide invoices`.

### D-1: Are amounts kept in cents or in euros?  [blocks: T1, T2]  [reversible: costly]
**Status:** decided · **Raised:** 2026-03-02 by lead · **Decided:** 2026-03-02
**Answer (user):** A. Whole cents everywhere.
**Unblocked:** T1, T2
**Why it matters now:** every function takes or prints an amount.
**Context:** The orders table holds cents.
**Options:**
  A. Cents — no rounding until VAT
  B. Euros — reads better, and every sum needs rounding
**Recommendation:** A because it matches the table. Confidence: high.
  What would change it: a supplier that sends fractions of a cent. If it turns out wrong: three functions change, a day's work.
**Timeline impact:** none for either.

### D-2: Is VAT rounded on each line, or once on the invoice?  [blocks: review]  [reversible: costly]
**Status:** open · **Raised:** 2026-03-05 by lead
**Why it matters now:** nobody can say whether T3 is right, and the two differ by a cent or two.
**Context:** R3 says "their sum with VAT" and doesn't say when to round. The code rounds once.
**Options:**
  A. Once, on the invoice — as the code does now
  B. On each line — matches the old system's invoices, and T3 changes
**Recommendation:** A because it is simpler to check by hand. Confidence: medium.
  What would change it: the accountant compares with the old invoices. If it turns out wrong: the totals differ by cents, half a day.
**Timeline impact:** none for A, half a day for B.
