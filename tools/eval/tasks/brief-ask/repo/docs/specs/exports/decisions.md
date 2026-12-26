# Decisions — exports

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide exports`.

### D-1: Does the file's name hold the date the export ran, or the date of its orders?  [blocks: T1]  [reversible: yes]
**Status:** decided · **Raised:** 2026-03-02 by lead · **Decided:** 2026-03-03
**Answer (user):** A. Finance looks files up by the day they are about.
**Unblocked:** T1
**Why it matters now:** T1 writes the name, and finance opens the file by it.
**Context:** The export starts after midnight, so the two dates always differ (docs/notes/exports.md).
**Options:**
  A. The orders' date — finance finds a day's file by that day
  B. The run's date — matches the scheduler's log
**Recommendation:** A because people read the name. Confidence: high.
  What would change it: a script that matches names to runs. If it turns out wrong: rename the files, an hour's work.
**Timeline impact:** none for either.
