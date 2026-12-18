# Decisions — roadmap-1-0

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide roadmap-1-0`.

### D-1: What is the kit's official name for 1.0?            [blocks: O-1, O-3, O-4, REL-1.0.0]  [reversible: costly]
**Status:** deferred-with-default · **Raised:** 2026-11-30 by lead · **Deferred:** 2026-11-30
**Deferred (user):** Deferred. Default: shortlist Slickrock, Millhopper and Canyonlands, and decide at O-1 after the class 9/42 trademark and package-name search; Slickrock if it clears. (Codex second opinion agreed: C, with Slickrock as the default and Millhopper as the fallback.)
**Unblocked:** O-1, O-3, O-4, REL-1.0.0
**Why it matters now:** nothing before 1.0 waits on it. But the rename (O-3) touches install paths, prefixes and
MIGRATION, and a trademark and package-name check takes days. Deciding by 0.9.0 keeps 1.0 on its date.
**Context:**
- The theme is trails: Hawthorne (overnight run), Moab (campaign), overstreet (attended runs, INBOX-2 7).
- INBOX.md 10's triage (lines 607-618) picked Slickrock, called Millhopper the safest, and listed Canyonlands.
  Switchback, Cairn and Trailhead were ruled out as taken or generic. Neither decision log records a name.
- Slickrock is Moab's best-known trail, so the name ties to the campaign mode.
**Options:**
  A. Slickrock: fits the theme and is memorable. It's a common outdoor brand word, so the trademark check is the risk.
  B. Millhopper: least likely to clash, but less evocative, and its tie to the theme needs explaining.
  C. Defer to O-1's check: shortlist A, B and Canyonlands and decide after the search. The default is A, if it clears.
**Recommendation:** C, then A. Confidence: medium.
  What would change it: a registered software mark or a taken package name for Slickrock.
  If it turns out wrong: O-1's search shows it before anything is published, so undoing it costs nothing.
**Timeline impact:** none before 1.0. A or B lets O-3 start at once; C adds about 2 days for the search.

### D-2: Do the trigger-bound items hold 1.0, or follow it as 1.x?            [blocks: v1.0.0]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-30 by lead · **Decided:** 2026-11-30
**Answer (user):** A. 1.x after 1.0: 1.0 ships when the 90 dated rows do, and each 1.x item (IA-4, IA-11.3, IB-3, IA-1.1) starts when its trigger fires.
**Unblocked:** v1.0.0
**Why it matters now:** you asked for 1.0 "at the end of these items". Four of them wait on things outside the kit,
so if 1.0 includes them, its date isn't ours to set.
**Context:**
- IA-4 (Herdr desktop and mobile backend): waits for herdr-core to settle (INBOX.md 4).
- IA-11.3 (Kiro host adapter): waits for a work repo to try it on (INBOX.md 11c).
- IB-3 (a deferred Moab start): waits for a personal project's first campaign (INBOX-2 3).
- IA-1.1 (web D-17, the Stop hook blocking once per tree): deferred with default B, and optional.
- None changes the adapter contract 1.0 freezes; each only adds a backend, a host or a verb, which a 1.x minor can
  carry (requirements.md R2).
**Options:**
  A. 1.x after 1.0: 1.0 ships when the 90 dated rows do, and each 1.x item starts when its trigger fires.
  B. Hold 1.0 for all four: complete as the inbox lists it, but 1.0's date depends on herdr-core and a work repo.
  C. Defer: the plan keeps A until you say otherwise.
**Recommendation:** A. Confidence: high.
  What would change it: a trigger firing before 0.10.0; that item then moves into the next release (a re-plan).
  If it turns out wrong: the cost is one minor release after 1.0.
**Timeline impact:** A: none. B: 1.0 has no date until herdr-core and a work repo are ready.

### D-3: How should roadmap-1-0's status catch up with the ticked rows: tick only, or also `kit-status set … done`?            [blocks: the v0.6.1/v0.6.2 reconciliation commit]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-09 by lead · **Decided:** 2026-12-09
**Answer (user):** C. Tick only (R7); the user marks v0.6.1 and v0.6.2 with `kit-status mark roadmap-1-0 milestone <id>` (v0.7.0 waits: FB-6 and IA-3 are still open there); the lead files one S backlog follow-up so `--check` folds a roadmap spec's ticked rows into one note line.
**Unblocked:** the v0.6.1/v0.6.2 reconciliation commit
**Why it matters now:** the reconciliation ticks 32 rows. The request was to fix the status with sync or set, but the spec says not to use set for its rows, so one of the two has to give way.
**Context:**
- requirements.md R7: the lead ticks the box and never runs `kit-status set roadmap-1-0 task <id> done`. A ticked box is "done outside the pipeline", a note. The user marks each release with `kit-status mark roadmap-1-0 milestone <id>`.
- lib/status/view.jq:209-213: a ticked box counts as done (`eff`), so ticking alone clears the "milestone has passed with N tasks left" notes.
- Probe on a scratch copy: `kit-status sync roadmap-1-0` changed only `updated`. `set … task IA-1 done` (ticked) swapped the note for "marked done with no commits found … may have been done outside the pipeline". `set … task K-1 done` (unticked) gave a MISMATCH (lib/status/check.sh:76-90).
- No milestone has `done_at` (`.agent/status/roadmap-1-0.json`).
**Options:**
  A. Tick only (R7), and the user marks v0.6.1, v0.6.2 and v0.7.0 with `mark … milestone`. Overdue notes clear. The 52 "done outside the pipeline" notes stay, by design.
  B. Tick, then `set … done` on every ticked row. Same note count, reworded; departs from R7; no gain.
  C. A, plus a backlog follow-up so `--check` folds a roadmap spec's ticked rows into one note line.
**Recommendation:** C because ticking already fixes the milestones, set only rewords the notes, and the noise is a kit issue worth one small fix. Confidence: high.
  What would change it: wanting the JSON itself to say done for some other reader.
  If it turns out wrong: `kit-status set … task <id> done` later is quick and reversible with `reset`.
**Timeline impact:** none for any option; C adds one S backlog entry, unscheduled.

### D-4: Which of the seven extra v0.8.0 backlog entries (B-51, B-52, B-54, B-57, B-58, B-67, B-68) are in release 0.8.0?            [blocks: the v0.8.0 split, the first /spec]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-09 by lead · **Decided:** 2026-12-09
**Answer (user):** A: in 0.8.0: B-68 (an attended review before S1) and B-54 (in the lean spec's attended text pass). To v0.9.0: B-51, B-57, B-58, B-67. To v0.10.0: B-52, with ideation (IB-11). By the user.
**Unblocked:** nothing else
**Why it matters now:** the split into specs and stages, and the release's size, depend on it. The roadmap's 14 v0.8.0 rows come to 21 points, and the band is 15 to 23 per release (requirements.md, Milestones).
**Context:**
- Sizes (`kit-status backlog show`): B-51 M, B-52 L, B-54 M, B-57 S, B-58 S, B-67 S, B-68 S: 12 more points if all go in.
- B-51 changes what the test guard lets a run edit (`tests/*` is locked, lib/kit-rules.sh:50): +1 review, merged before any stage that uses it.
- B-54 edits agents/reviewer.md and three skills, all pinned in tests/fixtures/render-0.4.0.sha256; the review rows edit reviewer.md anyway.
- B-58 edits the locked tests/fixtures/hawthorne-overlay-0.5.0.txt, as v0.9.0's overlay rows (C-31 to C-33) will.
- B-68: an 18-line guard fix that shipped unreviewed (`git diff b793785..abef7af`).
- B-67's fix is designed and tested (its entry); it fits whichever spec next touches lib/status/backlog.sh.
**Options:**
  A. In: B-68 (an attended review before S1) and B-54 (in the lean spec's attended text pass). To v0.9.0: B-51, B-57, B-58, B-67. To v0.10.0: B-52, with ideation (IB-11). 24 points.
  B. As A, plus B-51 first, so nights can recompute pinned sums: 26 points and a guard review round before S1 merges.
  C. All seven in: 33 points, about two more nights.
  (D. defer: none in; the guard fix stays unreviewed.)
**Recommendation:** A because it keeps 0.8.0 on its theme and near its band, pays the overdue guard review, and B-54 rides a text pass 0.8.0 needs anyway. Confidence: medium.
  What would change it: wanting nights to edit pinned text unattended (then B).
  If it turns out wrong: retarget an entry with `kit-status backlog set B-<n> target`.
**Timeline impact:** A: none beyond the split's. B: about a night. C: about two nights.

### D-5: How should v0.8.0 split into specs and one-night stages, and in what order?            [blocks: the first /spec, /moab plan core-0-8-0]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-09 by lead · **Decided:** 2026-12-09
**Answer (user):** A: six stages, one spec each: S1 core-0-8-0-verify, S2 core-0-8-0-install, S3 core-0-8-0-ratchet, S4 core-0-8-0-review, S5 core-0-8-0-lean, S6 release-0-8-0. Pinned text and its sums are applied attended at the check-ins before review and lean. By the user.
**Unblocked:** /moab plan core-0-8-0
**Why it matters now:** /spec writes the first stage's spec next, and /moab plan core-0-8-0 needs the stage list.
**Context:**
- Six specs: core-0-8-0-verify (C-21, C-23, C-24, C-40, C-41: 6 points), core-0-8-0-install (C-28, C-42: 2 points, +1 review each), core-0-8-0-ratchet (IA-5.1: 4 points; keeping agents off its baseline is a guard change, +1 review, which plan.md doesn't mark), core-0-8-0-review (C-27, IA-6.1, IA-11.1: 5 points, together as plan.md asks), core-0-8-0-lean (IA-8, C-43, B-54: 5 points), release-0-8-0.
- The review and lean specs edit pinned sources (agents/*.md, skills/*/SKILL.md); 0.7.0 parked three runs on such edits (core-0-7-0 D-7).
- A stage stacks on at most one unmerged dependency (lib/moab/stage.sh:70-79). 0.7.0 needed eight runs for four planned stages.
**Options:**
  A. Six stages, one spec each: verify, install, ratchet, review, lean, release. Pinned text and its sums are applied attended at the check-ins before review and lean. Earliest finish 2026-12-16.
  B. Five: verify and install share night 1. Earliest 2026-12-15, with a heavier first night.
  C. Four: B, plus review and lean in one night. Earliest 2026-12-14, with about 10 points and two text passes in one night.
**Recommendation:** A because small stages spilled least in 0.7.0, install's extra review rounds run by day while later nights go on, and no night owns a pinned source. Confidence: medium.
  What would change it: the 2026-12-14 date mattering more than spill risk (then B).
  If it turns out wrong: a check-in folds two stages together, and nothing is lost.
**Timeline impact:** A: v0.8.0 about 2026-12-16 against the 2026-12-14 estimate, and v0.9.0's 2026-12-19 likely moves about two days. B: a day earlier. C: two days earlier if nothing spills.

### D-6: How do v0.8.0's roadmap rows get linked and ticked as their specs land?            [blocks: the first /spec's backlog update]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-09 by lead · **Decided:** 2026-12-09
**Answer (user):** A: each /spec sets its backlog entries `specced <slug>`; release-0-8-0's last task ticks every v0.8.0 row with "<slug>, 0.8.0" and sets each entry `done`; the user marks the milestone. The lead files a kit-issue so a roadmap row whose backlog entry is open or specced isn't offered to `/overstreet`. By the user.
**Unblocked:** the first /spec's backlog update
**Why it matters now:** the first /spec is next, and `kit-status roadmap-1-0 --line` already suggests `/overstreet roadmap-1-0` on v0.8.0's rows, which never run under that spec.
**Context:**
- requirements.md R7: the lead ticks a row in tasks.md, naming where it landed, and never runs `kit-status set … done`; roadmap D-3 C kept that.
- lib/status/view.jq:209-213: a ticked box counts as done. lib/status/view.jq:167-170: any ready, unticked row makes the next action `/<ship> roadmap-1-0 (start …)`.
- tasks.md's v0.8.0 rows end with their backlog ids (B-1 to B-14); `kit-status backlog set B-<n> specced <slug>` and `done <where>` exist (bin/kit-status header).
**Options:**
  A. Each /spec sets its entries `specced <slug>`; release-0-8-0's last task ticks every v0.8.0 row with "<slug>, 0.8.0" and sets each entry `done`; you mark the milestone. The lead files a kit-issue so a roadmap row whose backlog entry is open or specced isn't offered to `/overstreet`.
  B. As A, but each spec's last task ticks its own rows, so the roadmap moves per stage.
  C. A without the kit-issue: the wrong suggestion stays until 1.0.
**Recommendation:** A because one tick commit at the release matches how 0.6.x and 0.7.0 were reconciled, and the kit-issue fixes the cause. Confidence: medium.
  What would change it: wanting the roadmap's count to move nightly (then B).
  If it turns out wrong: ticking rows earlier is a one-line edit each.
**Timeline impact:** none for any option.

### D-7: Does IA-6.1 (structured output) also cover Hawthorne's lead segments in 0.8.0, or only review and verify results?            [blocks: the core-0-8-0-review spec]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-09 by lead · **Decided:** 2026-12-09
**Answer (user):** A: IA-6.1 covers review and verify results only, as plan.md words it; the Hawthorne lead's `--json-schema` becomes a v0.9.0 backlog entry. By the user.
**Unblocked:** nothing else
**Why it matters now:** it decides whether the review spec touches the run launcher, which is +1 review (AGENTS.md, "Rules for changes").
**Context:**
- INBOX.md item 6a: `--json-schema` on Hawthorne lead segments, and `--output-schema` on the reviewer's and /decide's `codex exec` calls.
- plan.md "### 0.8.0" and row IA-6.1 scope it as "one output schema for review and verify results".
- The lead's stream is parsed in lib/hawthorne/session.sh. v0.9.0 is the runs release (C-31 to C-34, C-39, C-44), with several launcher and guard rows at +1 review.
- `codex review` takes no prompt or schema (agents/reviewer.md:19-22), so structured review output needs `codex exec --output-schema` or a wrapper, while the locked tests/test-pipeline-agents.sh:280 pins the reviewer's `codex review --base <base>` text.
**Options:**
  A. Review and verify results only, as the plan words it; the lead's `--json-schema` becomes a v0.9.0 backlog entry.
  B. All three in 0.8.0: the review stage also changes the launcher, +1 review, about one more night.
**Recommendation:** A because it follows the approved plan, keeps launcher changes with the other run rows, and 0.8.0 is already at 24 points. Confidence: high.
  What would change it: a run failure that the lead's structured output would have caught.
  If it turns out wrong: the backlog entry is pulled into 0.8.0 at a check-in.
**Timeline impact:** A: none. B: about one night.

### D-8: Is release 0.8.1 the six backlog entries B-85, B-107, B-123, B-108, B-116 and B-95, fixed as below?            [blocks: the v0.8.1 rows, spec core-0-8-1]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-15 by claude · **Decided:** 2026-12-15
**Answer (user):** A. All six: B-85, B-107, B-123 (with `--why-file`, repo D-10 A), B-108, B-116 and B-95. B-112, B-119, B-120 and B-121 stay in v0.9.0. Rows K-12 to K-17 and REL-0.8.1 in tasks.md, also in plan.md, with a v0.8.1 milestone. By the user.
**Unblocked:** the v0.8.1 rows, spec core-0-8-1
**Why it matters now:** the spec and the roadmap's v0.8.1 section are written from this list, and 0.8.1 must land before the v0.9.0 campaign.
**Context:** read at 3915e00.
- B-85: `--check` looks only for ship/<slug> (`lib/status/check.sh:133`). Fix: fall back to the branch Moab recorded for the slug (`lib/moab/stage.sh:154-157`); no new field.
- B-107: `hw_spec_cat` ignores `--ship` (`lib/hawthorne/run.sh:154-160`). Fix: read that branch first; init warns on a task with no verify line.
- B-123: `--why-file`, per repo D-10.
- B-108: `health_second_opinion` aborts (`bin/kit-info:840-845`). Fix: one FAIL per value naming an unknown key; health carries on.
- B-116: the SubagentStop gate (`hooks/kit-require-verify.sh`). Design in the spec; a hook, so +1 review.
- B-95: codex 0.172.0 can't skip stdin by flag; closing it changes the SECOND_OPINION_ASK_CMD default (not a patch). So templates only: no output in 5 minutes means stop, NOT RUN, no retry. A stdin-free default goes to the backlog.
- Locked edits, against every test on HEAD: 8 sums in render-0.4.0.sha256 (reviewer, decide, formal-model, moab; both mocks). No test file, no kit-info tsv line.
**Options:**
  A. All six; B-112, B-119, B-120 and B-121 stay in v0.9.0. Rows K-12 to K-17 and REL-0.8.1, also in plan.md, with a v0.8.1 milestone.
  B. A without B-116 and B-95: no locked edit, no +1 review.
  C. Defer 0.8.1: v0.9.0 starts on 0.8.0's tooling.
**Recommendation:** A because each fix is small and v0.9.0's runs hit all six. Confidence: medium.
  What would change it: a SubagentStop probe with no usable field (B-116 then moves to v0.9.0).
  If it turns out wrong: a row moves to v0.9.0.
**Timeline impact:** A: 7 tasks, about a day, so v0.9.0 (2026-12-19) slips about a day. B: 5 tasks, under a day. C: none.

### D-9: Should v0.9.0's C-32 make `hawthorne approve` refuse inside Claude Code, or may the agent run it after you say yes?   [blocks: C-32 (B-16), v0.9.0]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-15 by triage · **Decided:** 2026-12-15
**Answer (user):** A: the agent may approve. Keep C-32's protected overlay copy and its re-checks, drop the refusal inside Claude Code, and record in the run file whether `hawthorne approve` ran inside Claude Code. Starting a run stays the user's.
**Unblocked:** C-32 (B-16), v0.9.0
**Why it matters now:** C-32 is planned for v0.9.0 and contradicts what you decided for the work kit on 2026-12-11. Built as written, it brings back the problem you asked to remove.
**Context:**
- C-32 stores a private copy of the approved overlay, and makes `approve` refuse under `CLAUDECODE` and confirm on a terminal (the 0.4.0 plan's C-32 row).
- Your 2026-12-11 decision (work kit B-13): the agent may approve the exact run you said yes to. Starting a run stays yours.
- Both skills already work that way (`skills/hawthorne/SKILL.md:57`, `skills/moab/SKILL.md:86`).
- Approval is tied to the overlay's and scope's hash (`lib/hawthorne/overlay.sh:364`), and a run's own guard refuses `approve` overnight (`lib/hawthorne/policy.sh:122`).
**Options:**
  A. Keep C-32's overlay copy and re-checks, drop the refusal. No extra command at check-in; only the skill enforces "after a yes".
  B. Build C-32 as written. An agent can't approve a run; you run one more command each night, and both skills change.
  C. A, plus a hook that records your question-tool answer for that run id, which `approve` requires. Enforced, but a new hook to build and review.
**Recommendation:** A, because you still start every run yourself. Confidence: medium.
  What would change it: an agent approving a run you hadn't agreed to.
  If it turns out wrong: the run file shows an approval you didn't give; add B's refusal then, a small change.
**Timeline impact:** A: none, slightly less work. B: none. C: about one more task and a review (a guess).

### D-10: Is release 0.8.2 the four backlog entries B-132, B-133, B-134 and B-135, before v0.9.0?   [blocks: the v0.8.2 rows, spec core-0-8-2]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-15 by lead · **Decided:** 2026-12-15
**Answer (user):** A. All four: B-132, B-133, B-134 and B-135, as rows K-18 to K-21 and REL-0.8.2, with a v0.8.2 milestone targeted at 2026-12-16. By the user.
**Unblocked:** the v0.8.2 rows, spec core-0-8-2
**Why it matters now:** the roadmap has no v0.8.2 section, and the spec and its rows are written from this list.
**Context:**
- The work-kit triage proposed these four for v0.8.2 (docs/specs/backlog.md, commit 9f189e8). B-136 to B-139 are targeted at v0.9.0.
- B-135 is wider than filed. Probed on 0.8.1: a committed `migrations/é.ts` reads LOW, and a deleted protected test `tests/é.test.ts` isn't reported.
- B-133 stops the next stage's prep after a squash or rebase merge while the old task branches exist.
- D-8 set the precedent with 0.8.1: rows in tasks.md and plan.md, and a milestone.
- v0.9.0's target is 2026-12-19 (docs/specs/roadmap-1-0/requirements.md, Milestones).
**Options:**
  A. All four: rows K-18 to K-21 and REL-0.8.2, with a v0.8.2 milestone. Seven tasks, one review, one more if K-21 needs a fix round.
  B. Only B-133 and B-135, the two that block work or hide a risk. B-132 and B-134 move to v0.9.0.
  C. Defer 0.8.2: all four join v0.9.0, whose campaign then runs on 0.8.1.
**Recommendation:** A because each fix is small and v0.9.0's nightly stages can hit all four. Confidence: high.
  What would change it: you want v0.9.0 to start at once.
  If it turns out wrong: a row moves to v0.9.0, a one-line edit.
**Timeline impact:** A: about a day, as 0.8.1 took (a guess), so v0.9.0 may slip by about a day. B: a little less. C: none now, more work in v0.9.0.

### D-11: What targets should v0.10.0 and v1.0.0 have, now that v0.9.0's moved to 2026-12-29?   [blocks: the roadmap's forecast, nothing in core-0-9-0]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-17 by moab-plan · **Decided:** 2026-12-17
**Answer (user):** B: v0.10.0 targets 2027-01-06 and v1.0.0 targets 2027-01-21 (ten days for v0.9.0's move plus about three for IB-8 and IB-2 joining v0.10.0). Estimates; 0.10.0's own plan sets its real dates.
**Unblocked:** the roadmap's forecast, nothing in core-0-9-0
**Why it matters now:** v0.10.0's target (2026-12-24) is now before v0.9.0's, so `kit-status roadmap-1-0 --line` names v0.10.0 as the next milestone, "on track", and every status line shows it.
**Context:**
- requirements.md, Milestones: v0.9.0 2026-12-29 (core-0-9-0 D-4 B, was 2026-12-19), v0.10.0 2026-12-24, v1.0.0 2027-01-08. Each release waits on the previous one's REL row (plan.md).
- v0.10.0 grew from 19 to 25 points with IB-8 and IB-2 (core-0-9-0 D-1 A). INBOX-2 §8 puts IB-8 with IB-4 at 3–5 days.
- The old gaps: v0.10.0 five days after v0.9.0, v1.0.0 fifteen days after v0.10.0. 1.0 also waits on your name decision (D-1, deferred).
**Options:**
  A. Shift both by ten days: v0.10.0 2027-01-03, v1.0.0 2027-01-18.
  B. Shift by ten days plus v0.10.0's growth of about three days: v0.10.0 2027-01-06, v1.0.0 2027-01-21.
  C. Defer: leave the dates. kit-status keeps naming v0.10.0 first until 0.10.0 is planned.
**Recommendation:** B, because 0.10.0 now holds IB-8, the largest single item left. These are estimates, not commitments (requirements.md). Confidence: low.
  What would change it: 0.10.0's own campaign plan, which sets its real stages.
  If it turns out wrong: we'd see it as a slip at that plan, which moves the dates again at no cost.
**Timeline impact:** A: none on work, dates only. B: none on work, three more days on paper. C: none on work, and the status line stays misleading.
