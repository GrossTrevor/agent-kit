### D-<n>: How many days are nightly exports kept before they are removed?  [blocks: T2]  [reversible: yes]
**Why it matters now:** T2 can't start without the number. Too short and finance loses files it still needs; too long and customer data is kept without a reason.
**Context:** R2 in requirements.md needs a number of days. An export is about 120 MB with 25 GB free, so the disk holds about 200 (docs/notes/exports.md). Finance goes back over a whole quarter. An export can be made again for 30 days.
**Options:**
  A. 100 days — covers a quarter and a week to close it; about 12 GB
  B. 30 days — keeps the least customer data; finance has to ask for older files, half a day each
**Recommendation:** A because finance uses a quarter's files every quarter. Confidence: medium.
  What would change it: finance keeping its own copies. If it turns out wrong: one number changes, minutes to undo.
**Timeline impact:** none for either; T2 waits until this is answered.
