### D-3: tools/release-check.sh fails on main today: two locked S1/S2 tests read docs/specs/, which a release doesn't ship. Make the user's edit that skips those checks in a vendored copy?   [blocks: release-0-4-0 T4, S3's exit criterion "release-check passes"]  [reversible: yes]
**Why it matters now:** a run can't edit a locked test, so without this S3 can't reach `release-check: PASS 0.4.0`, and
0.4.0 doesn't ship.
**Context:**
- Run 2026-11-27 on `d4ead25` plus a docs commit: `release-check: FAIL sync-core`. 142 of 144 files pass in the
  vendored copy.
- The two failures are `tests/test-kit-info-config-trust.sh:249-252` and `tests/test-kit-info-stamp-trust.sh:202-208`.
  Each reads `$CORE/docs/specs/<slug>/release-notes.md`, and `.gitattributes` export-ignores `docs/specs/` (locked R55).
- `tests/test-release-files.sh` already handles this case with a `# SKIP` note.
- The patch is `docs/proposals/release-0-4-0-3.patch`, 28 lines. It wraps the release-notes checks in
  `if [[ -d "$CORE/docs/specs" ]]`, and the CHANGELOG check stays.
  - Proven on the scratch vendored copy: SKIP, 0 fail.
  - Proven on a checkout: every case runs, 0 fail.
  - `shellcheck -x -S style` is clean.
**Options:**
  A. Apply the patch at S3's check-in, with R1's `tests/lib.sh` line.
  B. Ship the release notes outside `docs/specs/`. That's still a locked edit, plus moving files.
  C. Defer: 0.4.0 ships with release-check failing, against the campaign's Definition of done.
**Recommendation:** A, because it is test-release-files.sh's own pattern, already proven. Confidence: high.
  What would change it: S2b editing those lines (check with `git apply --check`). If it turns out wrong: revert two
  hunks.
**Timeline impact:** A: about 5 min at the check-in. C: 0.4.0 slips.
