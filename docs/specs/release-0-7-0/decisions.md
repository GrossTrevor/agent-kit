# Decisions — release-0-7-0

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide release-0-7-0`.

### D-1: Which commit is the official v0.7.0: the one the overnight tarball was built from (0082910), or main now (f469ef3)?            [blocks: tagging v0.7.0, syncing kits]  [reversible: costly]
**Status:** decided · **Raised:** 2026-12-09 by lead · **Decided:** 2026-12-09
**Answer (user):** A, by the user on 2026-12-09: tag 0082910 (annotated, agent-kit-core 0.7.0) and publish the release-checked tarball as built; today's AGENTS.md lessons ship in the next release.
**Unblocked:** tagging v0.7.0, syncing kits
**Why it matters now:** a tag and a published tarball are what kits pin by checksum; once a kit has synced one, moving the tag or changing the tarball's bytes breaks that pin.
**Context:** `dist/agent-kit-core-0.7.0.tar.gz` was built from 0082910 after release-check PASSED on it (S4 exit criterion 3), and `sha256sum -c` still passes. Since then main gained only today's lessons in AGENTS.md (f469ef3) and `docs/specs/` changes, which releases leave out (README.md:56). So the tarball differs from main only in AGENTS.md, which is for agents changing the core, not for kits. Earlier tags: v0.6.0 annotated, v0.6.1 lightweight on the PR's merge commit; 0.6.2 has no tag.
**Options:**
  A. Tag 0082910 (annotated, "agent-kit-core 0.7.0") and use the tarball as built — no rebuild; the tag is exactly what was reviewed and release-checked. AGENTS.md's lessons ship in the next release.
  B. Release main now — run release-check on f469ef3 again (about 20 minutes plus its test run), rebuild with `make-release.sh --force`, then tag f469ef3. Includes the lessons; the reviewed tarball is replaced.
  C. defer — nothing is tagged; kits stay on 0.6.2.
**Recommendation:** A because the release-checked, reviewed bytes are the release, and the only difference is an agents-only doc. Confidence: high.
  What would change it: if kits' agents read the vendored AGENTS.md and need these lessons now.
  If it turns out wrong: ship 0.7.1 with the lessons; a tag is not moved.
**Timeline impact:** A none; B about an hour today, mostly release-check.
