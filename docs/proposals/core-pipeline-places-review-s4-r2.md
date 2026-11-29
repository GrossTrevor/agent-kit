# core-pipeline-places: S4 guard review round 2, findings filed unfixed

Round 2 (C-6's extra round, after the one fix round a run allows) reviewed `ship/core-0-4-0-s4-core-pipeline-places`.
Verdict: approve. No finding fails open against main: main has no SPECS_TRACKED, no `kit-info specs-ignored` and no
`kit-info isolation`, and `hooks/`, `lib/kit-common.sh` and `lib/kit-rules.sh` are unchanged against main. In every case
the clean-tree checks in preflight and /ship still catch the dirty tree that results.
Full verdict: `.agent/review/ship/core-0-4-0-s4-core-pipeline-places-r2.md`. Repros: `.agent/tmp/review-s4-r2/`
(`extract-cores.sh` puts round 1's core, 86adc7c, in `$TMPDIR/review-s4-r2/core-r1` for comparison).

## Findings (all low)
1. **A regression against round 1** (`lib/common.sh:170-193`, `kc_specs_exclude`). A SPECS_DIR that is, or passes
   through, a symlink to another directory inside the same repo gets a line covering only the link. The same goes for
   `link/../specs`. specs-ignored then exits 0 while git shows the target's files. Round 1's code exited 1 here.
   Repro: `repro-specs-links.sh` D, E, F.
2. **Round 1's finding 4, still open for an absolute SPECS_DIR.** The repo is reached through a symlinked path and
   `docs/specs` links out of the repo: returns 3 (outside). Repro: `repro-specs-links.sh` G.
3. **A `.gitignore` inside SPECS_DIR** (`*` then `!*.md`) makes `check-ignore docs/specs/` match the directory while its
   files stay visible. Repro: `repro-gitignore-inside.sh` I1, I2.
4. **check-ignore reads its argument as a pathspec:** a SPECS_DIR named `:specs` passes. Repro: `repro-specs-edges.sh` P.
   Fix: `GIT_LITERAL_PATHSPECS=1`, or pass `./<path>`.
5. **This one fails closed (the user loops at exit 1).** A glob character in the name is printed raw, and a SPECS_DIR
   inside a submodule gets a line for the outer repo's exclude file. Repro: `repro-specs-edges.sh` B2, S.
6. **This one fails closed (the lead parks).** `skills/hawthorne/SKILL.md:124-131` requires HEAD to be `test(<task>)`
   before the implementer starts. That contradicts "unless the plan says its tests are already committed", and it fails
   a resumed task. Repro: `render-c.sh`.

### D-<n>: Do S4 round 2's six low findings get fixed before 0.5.0 is cut, or ship as 0.5.0 known limits?   [blocks: the 0.5.0 release stage]  [reversible: yes]
**Why it matters now:** the run's one fix round is spent. Findings 1-4 let `kit-info specs-ignored` say "ignored" while
git sees spec files, though only under the new opt-in `SPECS_TRACKED=no`, and the clean-tree checks still catch it.
Finding 1 is a regression from round 1 inside this branch.
**Context:**
- The campaign's S2c check-in, D-13 A: only a finding that fails open against main gets a tightening fix; anything else
  is a known limit for the next release. None of these fails open against main (round 2 verdict).
- The reviewer's suggested fix for 1-3 is one change: walk SPECS_DIR's path component by component, give each in-repo
  link its own line without a slash and the physical target `/<rel>/`, and ask check-ignore about an existing directory
  without the trailing slash. Finding 4 is one environment variable. Finding 6 is one sentence of skill text.
- `docs/specs/core-pipeline-places/release-notes.md` "Known limits" doesn't list these yet.
**Options:**
  A. A small fix task by day, or in the next stage, before 0.5.0 is cut: the component walk, the literal pathspec and
     the skill sentence, with a new test file, then one guard review. About 1-1.5 h including the review.
  B. Ship them as 0.5.0 known limits: add the six to release-notes.md's Known limits, and fix in 0.5.1.
  C. Defer: B, the D-13 A default.
**Recommendation:** A, because finding 1 is a regression this branch introduced, the fix is small and local to
`kc_specs_exclude`, and 0.5.0 isn't cut yet. Confidence: medium.
  What would change it: a release date for 0.5.0 that can't take another guard round.
  If it turns out wrong: a kit using SPECS_TRACKED=no sees its specs as untracked files in `git status`, and the
  clean-tree checks stop /ship and Hawthorne. Cost: the same fix in 0.5.1.
**Timeline impact:** A adds about 1-1.5 h before the release stage. B and C: none.
