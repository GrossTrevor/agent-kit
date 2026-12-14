# Decisions — release-0-8-0

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide release-0-8-0`.

### D-1: When are B-1 to B-14, B-54, B-68, B-90 and B-96 set `done`, now that S7's night can't run `kit-status backlog set`?            [blocks: S7 prep, T6]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-14 by check-in · **Decided:** 2026-12-14
**Answer (user):** A: the lead sets all 18 at the check-in after S7, on main, naming core 0.8.0, <spec>; S7's exit criterion 4 keeps only the roadmap ticks, and the Definition of done still checks the backlog at moab close. By the user, 2026-12-14.
**Unblocked:** S7 prep, T6
**Why it matters now:** S7's exit criterion 4 wants them `done` by the end of the night, but the night can't write the backlog, so that criterion would fail by construction. campaign.md has to say where the sets happen before S7 is approved.
**Context:**
- A run's overlay allows `kit-status set|sync|init` and the decision verbs, not `backlog` (`lib/hawthorne/overlay.sh:136-141`); the journal's S4 quirk says the same.
- campaign.md S7 exit 4: "every v0.8.0 roadmap row is ticked ..., and B-1 to B-14, B-54, B-68, B-90 and B-96 are `done`". The Definition of done repeats the backlog half, checked at `moab close`.
- Today B-10 and B-14 are `open`, the other 16 `specced`. B-14 is the release itself.
**Options:**
  A. The lead sets all 18 at the check-in after S7, on main, naming `core 0.8.0, <spec>`. S7's exit 4 keeps only the roadmap ticks; the Definition of done still holds the backlog. One campaign.md edit, and you approve it again.
  B. Set the 17 that have landed at today's check-in, and B-14 the morning after. Same campaign.md edit, and 17 entries say "core 0.8.0" a day before 0.8.0 exists.
  C. Add `backlog set` to the run's overlay: a core change to a run's allow list, outside this release.
**Recommendation:** A, because every entry is set once, when the release it names exists. Confidence: high.
  What would change it: wanting the backlog to read done before S7 runs.
  If it turns out wrong: an entry is left unset, which `moab close`'s Definition of done check shows; set it then.
**Timeline impact:** none for A or B; C adds a guard-adjacent change and its review, a day at least.

### D-2: Should a ticked v0.8.0 roadmap row put `: core 0.8.0, <spec>` before its ` (B-<n>)`, where the locked seed test reads the B-id?            [blocks: T4]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-14 by planner · **Decided:** 2026-12-14
**Answer (user):** A: a ticked row reads '- [x] <row text>: core 0.8.0, <spec> (B-<n>)', so the locked seed test reads the B-id; design.md's sentence corrected. By the user, 2026-12-14.
**Unblocked:** T4
**Why it matters now:** design.md ("The roadmap") appends the note after `(B-<n>)`; then the locked `tests/test-backlog-seed.sh` fails, and T4 parks at night.
**Context:**
- The seed test reads a row's B-id only from a trailing ` (B-<n>)` (main's `tests/test-backlog-seed.sh:185`) and needs each roadmap-sourced seed line named by its row (`:235-237`). T1's patch changes neither.
- Planner's scratch copies of main with T1 applied: note at the end, 47/48 (B-1 to B-14 unnamed); note before ` (B-<n>)`, 48/48, and `tests/test-clean.sh` 3/3.
- R10 asks for the text, `(B-<n>)` and `: core 0.8.0, <spec>`, not their order. R17: no test edit but T1.
**Options:**
  A. `- [x] <row text>: core 0.8.0, <spec> (B-<n>)`. The test passes unchanged; the lead corrects design.md's sentence.
  B. Keep design.md's order; you widen T1's locked edit to allow a note after the B-id, before prep.
  (C. defer — T4 follows design.md, fails and parks; the ticks wait for the check-in.)
**Recommendation:** A, because it meets R10 and leaves the locked test as T1 leaves it. Confidence: high.
  What would change it: something that reads a release note at the very end of a row (none found; a guess).
  If it turns out wrong: one edit per row later; the seed test catches a wrong order.
**Timeline impact:** none for A; B adds a locked edit before prep; C moves S7's exit 4 (the ticks) to the check-in.
