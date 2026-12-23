# Decisions — core-0-9-0-fixes

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-9-0-fixes`.

### D-1: A redirect takes codex out of the sandbox exclusion: does S8 ship only B-137's flag, and send B-124 back to the backlog?            [blocks: T1, campaign.md S8 exit 2]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-23 by spec · **Decided:** 2026-12-23
**Answer (user):** A, the user's, at the 2026-12-23 check-in: S8 ships B-137's flag only. The default SECOND_OPINION_ASK_CMD becomes codex exec --skip-git-repo-check "<prompt>", SECOND_OPINION_CMD stays, and B-124 goes back to the backlog with the probe result (a redirect in the value takes codex out of the kit's codex exec * sandbox exclusion). Campaign S8 exit criterion 2 is reworded, and the user approves campaign.md again.
**Unblocked:** T1, campaign.md S8 exit 2
**Why it matters now:** B-124's planned fix (`</dev/null` in the default) breaks every kit's second opinion, and S8's exit criterion 2 asks for it. T1 can't be planned until the scope is settled.
**Context:**
- Probe, 2026-12-23, codex 0.172.0, this machine's `codex exec *` exclusion: the bare command ran outside the sandbox and answered. With `</dev/null` at the end or the start, it ran sandboxed and failed (requirements.md, R1 to R5).
- `codex review --help`: it reads stdin only for a `-` prompt, so `SECOND_OPINION_CMD` never hung.
- The 10-minute bound (K-17, 0.8.1) still caps a hang.
- B-137's `--skip-git-repo-check` keeps the `codex exec *` match.
**Options:**
  A. Ship B-137's flag. B-124 goes back to the backlog with the probe, for a later minor. Exit 2 is reworded, and the user approves campaign.md again. Size S.
  B. Add a core wrapper that closes stdin, which kits exclude. That's a new command, every kit's settings change, and Size M on top of an eight-entry night.
  (C. defer: A.)
**Recommendation:** A because B adds a command and a settings change to the night with the most entries. Confidence: high.
  What would change it: a spelling Claude Code still matches that closes stdin.
  If it turns out wrong: a review hangs up to 10 minutes, as today. B-124 is still open.
**Timeline impact:** none for A; B likely spills S8 past one night.

### D-2: How does `moab close` tell a later task from a lesson, and does it file it itself (B-57)?            [blocks: T4]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-23 by spec · **Decided:** 2026-12-23
**Answer (user):** A, the user's, at the 2026-12-23 check-in: a fifth journal kind, follow-up. moab close files each with kit-status backlog add --kind follow-up before archiving, lists the B-ids in final-report.md, and a second close never files an entry twice (R16 to R19).
**Unblocked:** T4
**Why it matters now:** T4's code and test depend on it. A heuristic on the text and an explicit kind are different tasks.
**Context:**
- `cmd_close` (`lib/moab/checkin.sh:189-199`) proposes every lesson, dead-end and decision for AGENTS.md. There are four journal kinds (`lib/moab/campaign.sh:228`).
- The origin: "candidate for a later task" lines became lesson proposals (INBOX-2 item 12).
- Since B-58 (S1b), a run's lead can run `kit-status backlog add` itself.
- CORE-RULES says that what's found but not done goes in the backlog, and run leads may add.
**Options:**
  A. A fifth kind, `follow-up`. Close files each one with `kit-status backlog add --kind follow-up`, lists the B-ids in the final report, and is safe to re-run (R17, R18). Size S.
  B. The same kind, but close only lists them in lessons-proposal.md as ready steps, and the user files them.
  C. No new kind. Close finds "later task" in the text. It's fragile and misses other wordings.
  (D. defer: B.)
**Recommendation:** A because a backlog entry is the agreed home, and filing it isn't a user-only action. Confidence: medium.
  What would change it: wanting to review each entry before it's filed.
  If it turns out wrong: a junk entry gets `kit-status backlog set B-<n> dropped`. That's cheap.
**Timeline impact:** none for any option.

### D-3: Does T1 add the redirect sentence to both ADAPTER.md rows, as R4 says, or only to the SECOND_OPINION_ASK_CMD row?            [blocks: T1, locked edits]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-23 by planner · **Decided:** 2026-12-23
**Answer (user):** A, the user's, at the 2026-12-23 check-in: both ADAPTER.md rows carry the sentence, as R4 was approved; the locked edit includes test-second-opinion-timeout-0-8-1.sh:253.
**Unblocked:** T1, locked edits
**Why it matters now:** the user's locked edits copy ADAPTER.md's two rows into `tests/test-second-opinion-timeout-0-8-1.sh` before prep, so the rows' text is fixed before the night.
**Context:**
- R4 (requirements.md) asks both rows to say a redirect, pipe or prefix takes a value out of a `sandbox.excludedCommands` pattern.
- `tests/test-second-opinion-timeout-0-8-1.sh:253-254` pins both rows byte for byte; the ASK row moves anyway (its default changes).
- The ASK row already says "settings as for `SECOND_OPINION_CMD`" (ADAPTER.md:368).
- Both variants were run on a scratch copy with T1's stand-in: each passes.
**Options:**
  A. Both rows, as approved. One more pinned line (:253) in a file the user edits anyway (14 changed lines in all).
  B. Only the ASK row, naming both keys. :253 stays; R4 is reworded and approved again.
  (C. defer: A.)
**Recommendation:** A because it keeps the approved spec and costs one line in a file already being edited. Confidence: high.
  What would change it: wanting the 0.8.x CMD row left as it is for kits that diff ADAPTER.md.
  If it turns out wrong: a later release trims the CMD row, with one locked edit.
**Timeline impact:** none for either option.

### D-4: S8 is estimated at 8 to 10.5 hours against a 10-hour night: run it as one night, or split it into two stages?            [blocks: S8 start]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-23 by planner · **Decided:** 2026-12-23
**Answer (user):** A, the user's, at the 2026-12-23 check-in: one night, with plan.md's cut rules; past hour 8 the night ends with notes and the stage resumes the next night.
**Unblocked:** S8 start
**Why it matters now:** a split is a re-plan of campaign.md, which the user approves before the stage is prepared; once the night starts it can't be split.
**Context:**
- S7 took 6.5 hours for four tasks and four review rounds; S8 has six code tasks, T7, and two +1-review tasks (T2, T3).
- plan.md's estimate (Needs attention 9): tasks about 5 hours, review rounds 2.5 to 3, the lead's verify runs 1 to 2.
- The campaign targets 2026-12-29; S9 starts the night after S8 merges (campaign.md).
**Options:**
  A. One night, with the plan's cut rules: `fast` after T1, T3 and T6 only; past hour 8 the night ends with the notes and the open finding, and the stage is resumed the next night.
  B. Two stages: S8a (T1, T2, T3 and a review), S8b (T4, T5, T6 and a review). Two reviews; S9 moves one night.
  (C. defer: A.)
**Recommendation:** A because a resume costs the same night as a split, and only when it's needed. Confidence: medium.
  What would change it: needing S8 merged by 2026-12-25 for certain.
  If it turns out wrong: the morning shows an unfinished review; resuming finishes it, and S9 moves one night.
**Timeline impact:** A: none, or one night if it runs over. B: one night.
