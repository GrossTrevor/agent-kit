# Decisions — core-0-9-0-locked

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-9-0-locked`.

### D-1: Which of B-136, B-50 and B-51 does S3's night take on?   [blocks: spec, planning]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-18 by lead · **Decided:** 2026-12-18
**Answer (user):** B, the user's, at the 2026-12-19 check-in: B-136 and B-50 in S3 tonight; B-51 moves to S8 (core-0-9-0-fixes), which now depends on S3.
**Unblocked:** spec, planning
**Why it matters now:** B-136 alone is L and changes the test guard (+1 review); S2 took 9 hours for five tasks and three review rounds, and a night past 10 hours leaves a stage half done.
**Context:**
- B-136: plan.md pins locked edits in a table, prep shows it, the approval hash covers it, and the test guard unlocks only those files for the run; about four tasks (backlog B-136).
- B-50 (M): prep and `kit-status --check` flag a task that owns a locked file the plan doesn't pin; it reuses B-136's parser (backlog B-50).
- B-51 (M): a pinned row bounded to recomputed sum lines; it builds on B-136's table (backlog B-51).
- The campaign's risk table says S3's spec splits work out if the plan runs past about 5 hours, and the check-in decides (campaign.md, Risks).
**Options:**
  A. All three tonight: about seven tasks plus the guard's review round; likely spills a day.
  B. B-136 and B-50 tonight; B-51 moves to S8, after the table is merged; campaign.md changes, approved again.
  C. B-136 only; B-50 and B-51 move to S8.
**Recommendation:** B because B-50 shares the table's parser and B-51 sits naturally on a merged table. Confidence: medium.
  What would change it: S8 looking too full for one more M entry.
  If it turns out wrong: S8 spills, and the check-in splits it into its own stage; one spare day covers it.
**Timeline impact:** A: S3 likely spills a day. B: none; S8 grows by one M. C: none; S8 grows by two M.

### D-2: Should the approved directory hold pinned.json only when the plan pins something, so no locked test needs an edit?   [blocks: T3]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-18 by planner · **Decided:** 2026-12-18
**Answer (user):** B, the user's, at the 2026-12-19 check-in: pinned.json and the record's pinned_sha are written only when .pinned isn't empty; the check needs both when the record names pinned_sha, and no pinned.json when it doesn't.
**Unblocked:** T3
**Why it matters now:** R7 writes `pinned.json` for every run, but three locked S2 assertions say a run's directory holds exactly `record.json settings.json`. As written, T3 turns them red and parks.
**Context:**
- R7, R8 (requirements.md): `pinned.json` always written; the supervisor's check fails without it.
- `tests/test-hawthorne-approved-copy.sh:143`, `tests/test-hawthorne-approve-review-r1-0-9-0.sh:322` and `tests/test-hawthorne-approved-copy-sessions.sh:285` compare the directory's list with `record.json settings.json`. None of their plans pins anything.
- R5 already keeps an empty table out of the hash, so a run with nothing pinned stays as 0.8.3's.
- The test guard reads only `pinned.json`; a missing one unlocks nothing (R11).
**Options:**
  A. As written: the user edits those three lines today, on the stage branch, to `pinned.json record.json settings.json`. They stay red until T3 merges, so T1's verify and the lead's fast runs fail in between.
  B. Write `pinned.json` and `pinned_sha` only when `.pinned` isn't empty. The check needs both when the record names `pinned_sha`, and no `pinned.json` when it doesn't. No locked edit.
  C. defer: the night takes B.
**Recommendation:** B because it needs no locked edit, keeps the suite green between tasks, and fails closed the same way. Confidence: medium.
  What would change it: wanting the file on every run, for audit.
  If it turns out wrong: a later stage writes `[]` too, with the three edits at a check-in.
**Timeline impact:** A: none if edited today, otherwise T3 parks. B: none.
