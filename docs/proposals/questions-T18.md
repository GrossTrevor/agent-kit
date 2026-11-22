# core-install T18: questions from the test-writer (unfiled; the lead files them)

### D-?: When the next release starts, what happens to `tests/test-release-files.sh`'s 0.3.0 pins?            [blocks: none in S4; the first post-0.3.0 change]  [reversible: yes]
**Why it matters now:** nothing in S4. The test pins `VERSION` to exactly `0.3.0`, wants `## 0.3.0 (<date>)` as
CHANGELOG.md's first `## ` heading, and wants no `## Unreleased`, as the plan says (plan.md T18; R54 "WHEN S4 ends").
After 0.3.0 the file is locked like every test (plan.md "Tests first"; AGENTS.md "Tests (D-1, R45)").
**Context:**
- design.md "From S1 to S3": each stage adds its bullets under `## Unreleased`. The first later stage that does that,
  or a 0.3.1 bump, turns this test red.
- `sync-core.sh` runs the release's own `tests/run.sh`, so a 0.3.1 release that still has this file fails its own
  sync into a kit (README "Working on it").
- Nobody can edit the file without the user's say-so.
**Options:**
  A. Keep it as written. The next release's spec retires it or relaxes it, as a test change the user approves.
  B. Change it now (still in T18): VERSION is at least 0.3.0, the CHANGELOG has a dated `## <VERSION>` entry and a
     dated `## 0.3.0` one, and `## Unreleased` is allowed above it. That's weaker for S4: a `## Unreleased` left in
     by mistake would pass.
  C. Defer, which means A.
**Recommendation:** A, because R54 is a check for the end of S4 and B would let through the mistake it's there to
catch. Confidence: medium. What would change it: a 0.3.x release planned before the next spec cycle.
If it turns out wrong: the first `## Unreleased` turns the test red; undoing it is one approved edit.
**Timeline impact:** none for S4 under either option. Under A, the next release takes one approved test edit.
