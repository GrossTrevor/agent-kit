# Decisions — core-0-7-0-backlog

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-7-0-backlog`.

### D-1: Where does the backlog live: `<SPECS_DIR>/backlog.md` written by kit-status, or an untracked `.agent/backlog.jsonl`?            [blocks: spec, T2-T7]  [reversible: costly]
**Status:** decided · **Raised:** 2026-12-08 by spec · **Decided:** 2026-12-08
**Answer (user):** A, by the user, 2026-12-08: backlog at <SPECS_DIR>/backlog.md, written only by kit-status backlog.
**Unblocked:** T2-T7
**Why it matters now:** every task builds on the store's format and place; changing it after S3 means migrating every entry.
**Context:**
- INBOX-2 item 12 proposed `<SPECS_DIR>/backlog.md`; item 9 proposed `.agent/ledger.jsonl`. The triage lead recommended the markdown file, with item 9's export reading it (`~/kits/INBOX-2.md:1018-1024`).
- The repo decision log already lives at `<SPECS_DIR>/decisions.md`, written only by `kit-status` from the main checkout (`lib/status/store.sh`, `decisions.sh`).
- The campaign's rollback assumes "a file in the repo; reverting S3 removes it" (`docs/specs/core-0-7-0/campaign.md:171`).
**Options:**
  A. `<SPECS_DIR>/backlog.md`: `### B-<n>:` entries, append-only, `kit-status backlog` the only writer; `SPECS_TRACKED` makes it shared or personal, like decisions.md.
  B. `.agent/backlog.jsonl`, untracked: easy to parse, never visible in a team repo, lost with the checkout.
  C. defer: A.
**Recommendation:** A because it reuses the decision log's writer, lock and branch rules, and you can read it. Confidence: high.
  What would change it: a team repo that must never show kit issues. If it turns out wrong: a one-off conversion script, plus `SPECS_TRACKED=false` meanwhile.
**Timeline impact:** none for either option.

### D-2: Does `/triage` ship in S3, with a new `SKILL_TRIAGE` key and your one locked fixture line at Wednesday's check-in, or wait for v0.8.0?            [blocks: spec, T1, T7]  [reversible: yes]
**Status:** superseded · **Raised:** 2026-12-08 by spec · **Decided:** 2026-12-08 · **Superseded:** 2026-12-08 by D-5
**Answer (user):** A, by the user, 2026-12-08: /triage ships in S3; T1 attended at Wednesday's check-in lands SKILL_TRIAGE, its rows and the user's fixture line.
**Unblocked:** T1, T7
**Why it matters now:** a new key fails `tests/test-kit-info.sh` ("no key is missing or extra") until `tests/fixtures/kit-info-defaults.tsv` has its row, a locked file only you edit (campaign D-7 A).
**Context:**
- Roadmap row IB-12 is "backlog-ledger with /triage" (`docs/specs/roadmap-1-0/plan.md:141`).
- `/triage` is a recipe: pick a batch, one read-only research agent per entry, a table; your picks go to `/spec` (`~/kits/INBOX-2.md:972-974`).
- S2b's T1 did the same kind of edit attended in about ten minutes (`docs/specs/core-0-7-0-overstreet/tasks.md`, T1).
- A new `SKILL_*` key also needs ADAPTER.md, MIGRATION.md (both tables) and a mock value (AGENTS.md, Rules for changes).
**Options:**
  A. Ship it: T1 at Wednesday's check-in lands the key, its rows and your fixture line together; the skill is the night's last task, so a slip parks only it.
  B. Defer: S3 ships the ledger, rules and wiring; `/triage` becomes a v0.8.0 backlog entry. No locked edit, a shorter night.
  C. defer: B.
**Recommendation:** A because the roadmap row includes it and the locked edit is one line. Confidence: medium.
  What would change it: you'd rather keep Wednesday's check-in to ten minutes. If it turns out wrong: the task parks and moves to v0.8.0, at no cost to the rest.
**Timeline impact:** A: about 15 minutes more at Wednesday's check-in, and about 40 minutes of the night (a guess). B: none.

### D-3: Which items does IB-12.1 seed into the backlog, and do the roadmap's rows leave the roadmap?            [blocks: spec, T6]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-08 by spec · **Decided:** 2026-12-08
**Answer (user):** A, by the user, 2026-12-08: seed the unreleased milestones' rows (v0.8.0 to v1.x), the open follow-up items not already roadmap rows, and D-7's two entries; roadmap rows stay, each gaining its B-id.
**Unblocked:** T6
**Why it matters now:** "move this roadmap's open rows" (`docs/specs/roadmap-1-0/plan.md:142`) reads as 99 rows, but 32 of them shipped in 0.6.1 and 0.6.2 and were never ticked, and S4 still ticks the v0.7.0 rows.
**Context:**
- Open rows in `docs/specs/roadmap-1-0/tasks.md`: v0.6.1 14, v0.6.2 18, v0.7.0 18, v0.8.0 14, v0.9.0 14, v0.10.0 7, v1.0.0 10, v1.x 4 (counted 2026-12-08).
- The roadmap closes with 1.0.0 and keeps its release order (roadmap R7, `requirements.md:50-55`).
- The follow-ups files' items mostly duplicate roadmap rows (K-1 to K-3, G-12, G-13), and several are already fixed.
- D-7 A adds two entries that aren't roadmap rows (campaign.md, S3 comment).
**Options:**
  A. Seed the 49 rows of unreleased milestones (v0.8.0 to v1.x), each with its milestone as a target; the still-open follow-up items not already a roadmap row; and D-7's two. Roadmap rows stay as the release plan, each with its B-id added.
  B. Move all 99 open rows and delete them from the roadmap. Imports shipped work, and S4 has nothing left to tick.
  C. defer: A.
**Recommendation:** A because it seeds only real open work, and keeps S4's ticking and the roadmap's milestones. Confidence: medium.
  What would change it: you want the roadmap to stop listing future rows. If it turns out wrong: a later pass deletes the rows that have B-ids.
**Timeline impact:** none for either option; B needs a CHANGELOG check of 32 rows that S3 has no time for.

### D-4: What target dates should core-0-7-0-backlog's two milestones have?            [blocks: spec]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-08 by spec · **Decided:** 2026-12-08
**Answer (user):** A, by the user, 2026-12-08: M1 2026-12-09, M2 2026-12-10.
**Unblocked:** spec
**Why it matters now:** `kit-status` reads the milestone table, and the campaign's forecast assumes S3 runs Wednesday night (campaign D-12 A).
**Context:**
- Campaign D-12 A: spec tonight, plan and prep at Wednesday's check-in, S3 runs Wednesday night 2026-12-09.
- The forecast finish is 2026-12-10, and the budget's last day is 2026-12-12 (`moab checkin core-0-7-0`, 2026-12-08).
- S4 (the release) depends on S3 merged.
**Options:**
  A. M1 "spec approved, plan and T1 landed" 2026-12-09; M2 "S3 merged: the backlog is on main" 2026-12-10.
  B. No dates: both targets `none`.
  C. defer: A.
**Recommendation:** A because it matches the campaign's plan, and `kit-status` flags a slip at the next check-in. Confidence: high.
  What would change it: S3 not running Wednesday night. If it turns out wrong: move the dates at that check-in, at no cost.
**Timeline impact:** none for either option.

### D-5: `/triage` also needs two locked render sums and its final text at the check-in: keep it in S3, or move it to v0.8.0?            [blocks: spec, T1]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-08 by spec · **Supersedes:** D-2 · **Decided:** 2026-12-08
**Answer (user):** B, by the user, 2026-12-08: /triage moves to v0.8.0 as a backlog entry; S3 has no locked edit and no attended T1.
**Unblocked:** spec, T1
**Why it matters now:** D-2's brief said one fixture line and about 15 minutes. That was wrong: every `skills/*/SKILL.md` needs a sum in `tests/fixtures/render-0.4.0.sha256` on both mocks (`tests/test-kit-info-render-stack.sh:234-256`, R4), so the skill's whole text must be final and land attended with them.
**Context:**
- D-2 A (decided tonight) rests on the 15-minute estimate (this log, D-2).
- Locked edits stopped three runs before (campaign D-7); a later wording fix to the skill re-breaks both sums.
- Without `/triage`, S3 needs no locked edit at all, and no attended T1.
**Options:**
  A. Keep it: the spec carries the skill's text in full (design.md); T1 at Wednesday's check-in lands it with the key, its rows, the defaults line and the two sums. About 30 to 45 minutes attended (a guess), and about 30 more tonight on the spec.
  B. Move `/triage` to v0.8.0 as a backlog entry: S3 ships the ledger, export, rules, wiring and seed. No locked edit, and no attended T1.
  C. defer: B.
**Recommendation:** B because it removes the night's only locked edit, and `/triage` loses nothing by waiting one release. Confidence: medium.
  What would change it: you want `/triage` in 0.7.0 itself. If it turns out wrong: it ships in v0.8.0, the next release.
**Timeline impact:** A: about 30 to 45 minutes more at Wednesday's check-in. B: none, and IB-12's roadmap row is ticked without `/triage`, naming its B-id.

### D-6: Does `kit-status backlog add` with no `--size` refuse (R6) or default to `?` (design §3)?            [blocks: T2]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-09 by hawthorne · **Decided:** 2026-12-09
**Answer (user):** A, confirmed by the user at the 2026-12-09 check-in: --size defaults to ?, as Hawthorne decided.
**Unblocked:** T2
**Answer (Hawthorne, review in the morning):** Option A. design §3 spells out the defaults and `?` is already R5's explicit "not sized yet" value, so R6's "missing" reads as "invalid" for size.
  To reverse: make `add` refuse a missing --size in lib/status/backlog.sh and add a new test file for it; entries filed with `?` keep it. (cost: a one-line code change and one new test file; no data migration.)
**Why it matters now:** R6 and design §3 disagree, and T2's implementer must pick one. T2's tests don't decide it: they always pass `--size`, and refuse only an invalid one.
**Context:**
- requirements.md R6: "IF an add's kind, size or title is missing or invalid ... refuse with exit 2".
- design.md §3: the synopsis shows `[--size S|M|L|?]`, and "Defaults: `--size ?`, `--target none`, ...".
- T9's seed passes `--size` on every line (plan.md, T9), so the seed works either way.
- `?` already means "size unknown" (R5), so a default of `?` loses nothing.
**Options:**
  A. Default to `?` (design §3): a quick add from a lead needs fewer flags. The list shows `?` until someone sizes it.
  B. Refuse with no `--size` (R6 as written): every entry is sized on purpose, at the cost of one more flag.
  (C. defer: A, the design's default, and R6 reads "invalid" for size.)
**Recommendation:** A because `?` is already the explicit "not sized yet" value and design §3 spells out the defaults. Confidence: medium.
  What would change it: you want every entry sized when it's filed. If it turns out wrong: a one-line change in `lib/status/backlog.sh` and a new test file; entries already filed keep `?`.
**Timeline impact:** none for either option.

### D-7: Fix R2-1 and R2-2 (bl_check regressions from the F1-F4 fix round) before S3 merges, or merge as it is?            [blocks: S3 merge]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-09 by verifier · **Decided:** 2026-12-09
**Answer (user):** A, by the user at the 2026-12-09 check-in: fix R2-1 (B-64) and R2-2 (B-65) on the S3 branch before it merges, attended, with a new test file and a re-review of the fix.
**Unblocked:** S3 merge
**Why it matters now:** review-r2.md reads `fix-needed` with both findings open. Merging ships two known `--check` bugs unless S4 fixes them before the tag.
**Context:**
- R2-1, medium (`lib/status/backlog.sh:322`): past 128 KiB of parsed backlog, a clean file reads as "can't be read", exit 1. This repo's 66 entries are about 17 KB as JSON.
- R2-2, low (`:329-335`): an unknown kind hides a bad status in the same entry; release-notes.md's `--check` bullet is false until fixed.
- Filed as B-64 and B-65 (target v0.7.0), and in Known limits. Each fix is a few lines plus a new test file; no locked test changes (review-r2.md).
**Options:**
  A. Fix both before the merge: one small task and a re-review of it.
  B. Merge S3 now; S4 fixes B-64 and B-65 before the tag.
  C. defer — the default is B, with Known limits as written.
**Recommendation:** A because this branch introduced both, in a check every kit runs, and the fixes are small. Confidence: medium.
  What would change it: S4's night is already full; then B.
  If it turns out wrong: A only delays S3's merge. Under B, if S4 drops it, a kit with a large backlog gets a false MISMATCH and exit 1, fixed in a patch.
**Timeline impact:** A moves M2 (2026-12-10) by an hour to a night (a guess). B: none for S3; S4 gains one S task.

### D-8: Fix R3-2 (an empty kind hides a missing or empty status) before S3 merges, or file it and merge?            [blocks: S3 merge]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-09 by moab-checkin · **Decided:** 2026-12-09
**Answer (user):** B, by the user at the 2026-12-09 check-in: R3-2 is filed as a backlog follow-up for v0.8.0, with a Known-limits bullet in release-notes.md, and S3 merges.
**Unblocked:** S3 merge
**Why it matters now:** review-r3.md reads `fix-needed` on R3-2 alone, so S3's evidence stays NOT READY until this is answered. It is the third round in a row to find another malformed-entry shape.
**Context:**
- R3-2, low (`lib/status/backlog.sh:334`, review-r3.md): an entry with an empty kind and a missing or empty status line gives only "no kind line"; "no status line" shows on the next `--check`. Only hand-edited entries can be shaped so; `backlog add` never writes one.
- Tested fix (`.agent/review/repro-r3c.sh`): a private `ks` field in `bl_parse`, dropped in `bl_public`; an entry with both lines missing then gives two lines, not one. Needs a new test file and a check of it.
- R2-1, R2-2 and R3-1 are fixed with tests (D-7 A).
**Options:**
  A. Fix it now with the tested change, a new test file and a reviewer check: about 30 minutes, and a further round may find another shape.
  B. File it as a backlog follow-up (target v0.8.0), add a Known-limits bullet naming the case, and merge S3.
  C. defer: B.
**Recommendation:** B because it's low, reachable only by hand-editing, reported on the next run anyway, and each round has found one more shape. Confidence: medium.
  What would change it: you want `--check` complete for 0.7.0. If it turns out wrong: a hand-edited entry needs two `--check` runs; a patch fixes it.
**Timeline impact:** A: S3's merge waits about 30 minutes. B: none.
