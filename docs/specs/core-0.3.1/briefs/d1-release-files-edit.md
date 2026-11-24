### D-1: Do you approve the one edit to the locked tests/test-release-files.sh that relaxes its 0.3.0 pins?   [blocks: T1, T16]  [reversible: yes]
**Why it matters now:** the test requires VERSION to be exactly 0.3.0. So 0.3.1 fails its own tests/run.sh, and every sync-core.sh with it. The file is locked, so only you can allow the edit.
**Context:**
- core-install D-8 (A, 2026-11-22) says to relax the pins in the next release's spec, as an edit you approve.
- tests/test-release-files.sh:35-48 holds the pins; its other checks are unaffected.
- The edit is design.md §1: VERSION is MAJOR.MINOR.PATCH, the first heading is `## <VERSION> (date)` with a real date, and no Unreleased heading is left. The edited test still passes on 0.3.0.
**Options:**
  A. Edit in place, the R54 block and the header only. About 10 lines. You `touch .agent/allow-test-edits` for T1, then delete it.
  B. Retire the file and move all its checks to a new file. About 150 lines copied. No locked edit, but the R55 and R57 checks need a fresh review.
  C. Keep the pins. No 0.3.x release can pass its own tests.
**Recommendation:** A, because it's the smallest change D-8 anticipated, and it keeps every other check as it was reviewed. Confidence: high.
  What would change it: wanting no locked-file edits at all; then B. If it turns out wrong: a bad version string passes the test, though make-release.sh still refuses a VERSION with no CHANGELOG entry.
**Timeline impact:** A none. B adds about an hour. C blocks the release.
