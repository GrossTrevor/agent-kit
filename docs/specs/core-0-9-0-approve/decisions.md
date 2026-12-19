# Decisions — core-0-9-0-approve

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-9-0-approve`.

### D-1: Where does C-32's approved overlay copy live, and which command writes it?   [blocks: T1, T2]  [reversible: costly]
**Status:** decided · **Raised:** 2026-12-18 by spec · **Decided:** 2026-12-18
**Answer (user):** A: start and resume write the approved copy under ~/.local/state/<KIT_NAME>/hawthorne/approved/, after the approval check, in the user's own shell. Approve stays as it is.
**Unblocked:** T2
**Why it matters now:** T1 and T2 build on the answer tonight. Approve may now run inside Claude Code (roadmap-1-0 D-9 A), whose sandbox can't write outside the repo, so the 0.4.0 plan's "approve writes a copy outside the workspace" no longer works as written.
**Context:**
- Each lead session runs with --settings on the live overlay (lib/hawthorne/session.sh:240), and the gate answers from the live file (hooks/hawthorne-gate.sh:31). Only the run guard's text match protects it (lib/hawthorne/policy.sh:126).
- A run's sandbox can write the checkout and TMPDIR only. Start and resume already refuse inside Claude Code (session.sh:64).
- D-9 A: keep the copy and its re-checks, drop approve's refusal.
**Options:**
  A. Start and resume write the copy under ~/.local/state/<KIT_NAME>/hawthorne/approved/, after the approval check, in the user's shell. Outside the lead's reach, no new step. Approve stays as it is.
  B. Approve writes the copy inside the repo, and the overlay denies writes to it (sandbox denyWrite and Edit/Write deny rules). Needs a Claude Code probe that denyWrite holds under --settings, and an interpreter that writes the file can still get past the rules.
  C. Approve writes it outside the repo, as the 0.4.0 plan did. Inside Claude Code that needs the sandbox off for one command each night: a prompt for you.
**Recommendation:** A, because it is the only option that is both out of the lead's reach and free of new steps. Confidence: high.
  What would change it: wanting the copy to exist before start, for example to show it at prep.
  If it turns out wrong: we'd see start refusing on boxes whose home can't be written. Moving the path is one function (hw_approved_dir).
**Timeline impact:** A: none. B: one probe by day, and the stage may slip a night. C: none, but one more prompt every night.

### D-2: When the overlay was approved again after a run started, does resume take the new one by itself?   [blocks: T1]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-18 by spec · **Decided:** 2026-12-18
**Answer (user):** A: resume refuses when the live overlay differs from the approved copy, and says to run it again with --new-overlay. With the flag it shows the added and removed allow rules, then takes the new overlay. Moab resume passes the flag on.
**Unblocked:** T1
**Why it matters now:** T1 writes resume's check. The campaign's S2 exit criterion says start and resume refuse when the approved copy and the live overlay differ, and this decides what that means after a legitimate re-approval.
**Context:**
- Re-approving between a stop and a resume is rare. The locked tests/test-hawthorne-overlay-cross-session.sh:159-162 does it with an identical overlay, which passes either way.
- Overnight, the lead can't run approve (lib/hawthorne/policy.sh:122). It could still forge the run file's approved block, because the run file sits in the repo.
- Under D-1 A, the copy's record outside the repo holds the approval hash that start saw.
**Options:**
  A. Resume refuses when the live overlay differs from the copy, and says to run it again with --new-overlay. With the flag it shows the added and removed allow rules, then takes the new overlay. Moab resume passes the flag on. A forged approval can't get through.
  B. Resume takes the new overlay when the run file holds a newer approval, and says so. No flag, but it trusts the run file, which the lead can write.
**Recommendation:** A, because resume is your moment at the keyboard, and the flag costs one word in a rare case. Confidence: medium.
  What would change it: re-approving mid-stage turning out to be common in campaigns.
  If it turns out wrong: we'd notice repeated refusals at resume. Switching to B is a small change in cmd_resume.
**Timeline impact:** A: none, plus a few lines in T4 (moab). B: none.

### D-3: What does C-39's per-session N count, and how does a campaign stage pass it?   [blocks: T3, T4]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-18 by spec · **Decided:** 2026-12-18
**Answer (user):** A: count the tasks that ended done or parked since the session launched. Start and resume take --per-session N, and moab start and resume pass it on. A stop beats a checkpoint.
**Unblocked:** T3, T4
**Why it matters now:** T3 and T4 implement it tonight. The roadmap row says only "after N finished tasks", and moab start doesn't pass hawthorne flags today (lib/moab/stage.sh:278).
**Context:**
- A parked task also fills the lead's context (its brief, its failed attempts). A spec's wrap-up (integrate, review rounds) isn't a task.
- S1b ran 3 tasks and 4 review rounds in one 5.4-hour session (the S1b report), and needed no restart.
- The default is off (core-0.4.0 plan C-39).
**Options:**
  A. Count the tasks that ended done or parked since the session launched. Start and resume take --per-session N, and moab start and resume pass it on. A stop beats a checkpoint.
  B. Count done tasks only. A night of parks never checkpoints.
  C. Set N at init (prep) as part of the approved scope, and add a moab prep flag for it. You'd choose it at prep instead of at start, and it touches the approval hash.
**Recommendation:** A, because parks cost context too, and the start flag is where the roadmap put it. Confidence: medium.
  What would change it: wanting N decided per stage in campaign.md.
  If it turns out wrong: we'd see sessions cut too early on park-heavy nights. Changing the count is one jq select.
**Timeline impact:** A: none. B: none. C: about one more task, and an approval-hash change that needs re-approval (a guess).

### D-4: When does the supervisor see a per-session checkpoint, given that hawthorne next never returns one between sessions?   [blocks: T3]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-18 by planner · **Decided:** 2026-12-18
**Answer (user):** A: one jq condition shared by cmd_next (which also needs segment_started) and the supervisor, which reads .finished_at_launch after the session ends. R23 holds; R21 reads as "a session that ended at a checkpoint".
**Unblocked:** T3
**Why it matters now:** T3 implements R21 tonight. As the spec is written, R21's trigger can't fire: the checkpoint note would never be written, and the lead would have to guess.
**Context:**
- hw_segment sets .segment_started = null when a session ends (lib/hawthorne/session.sh:272), and the supervisor calls cmd_next after that (:330).
- R23 says next returns no checkpoint without segment_started. R21 says the supervisor acts when next returns one. The two conflict (found by the planner).
- A fresh session starts anyway when work is left (:338). A checkpoint always follows finished tasks, so the stall counter already resets (:333). Only the note and R21's wording are at stake.
**Options:**
  A. One jq condition, shared by cmd_next (which also needs segment_started) and the supervisor (which reads .finished_at_launch after the session ends). R23 holds, and R21 reads as "a session that ended at a checkpoint". About 10 lines in T3.
  B. Keep segment_started set until the supervisor has asked next. That touches the budget clock (hw_deadline reads it, lib/hawthorne/run.sh:510), so it is riskier.
  C. Drop R23: next checkpoints whenever .finished_at_launch is set, a user's next between sessions included.
**Recommendation:** A, because it keeps both requirements' intent and touches no clock. Confidence: high.
  What would change it: wanting hawthorne next itself to report checkpoints outside a session.
  If it turns out wrong: the checkpoint test shows a missing or doubled note. The shared condition is one function to change.
**Timeline impact:** A: none. B: could move M2 by a fix round. C: none.

### D-5: When does the user add HAWTHORNE_APPROVED to tests/lib.sh:10's unset list?   [blocks: nothing tonight; any night under an installed 0.9.0]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-18 by planner · **Decided:** 2026-12-18
**Answer (user):** A: tonight, in the same locked-edit commit as the skill edit, on S2's stage branch: HAWTHORNE_APPROVED added to tests/lib.sh:10's unset list. Also keep the planner's default that moab start and resume refuse a flag they don't know (T4).
**Unblocked:** nothing tonight, any night under an installed 0.9.0
**Why it matters now:** After T2, a run's Bash commands inherit HAWTHORNE_APPROVED, and the gate then reads only that file. Locked gate tests run inside such a night would answer from that night's real approved copy and fail.
**Context:**
- The supervisor sets the variable for each session (requirements.md R13). Claude Code's commands inherit the session's environment, as they do HAWTHORNE_RUN.
- The locked gate callers set neither variable: tests/test-contract.sh:152, tests/test-hawthorne-guard-tighten.sh:172, the k3 tests and tests/test-hawthorne-ask-rules.sh.
- tests/lib.sh:10 already unsets the session's other variables (CLAUDECODE, HERDR_ENV and others), and it is a locked file.
- Tonight's run uses the installed release, which never sets the variable.
**Options:**
  A. Tonight, in the same check-in commit as the skill edit: one word, in place before any code sets the variable.
  B. In S3 (core-0-9-0-locked, the stage for locked edits). S3's spec would have to add it.
  C. Defer: nothing fails until 0.9.0 is installed, and the first night after that fails its verify.
**Recommendation:** A, because it costs one word in a commit the user already makes tonight. Confidence: medium.
  What would change it: wanting tonight's check-in limited to design.md's list.
  If it turns out wrong: the unset does nothing when the variable isn't set, so there is nothing to undo.
**Timeline impact:** none for any option, until 0.9.0 is installed.

### D-6: When a resumed run has no approved copy, does resume write one by itself?   [blocks: T1's fix round]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-18 by hawthorne · **Decided:** 2026-12-18
**Answer (user):** Option A, confirmed by the user at the 2026-12-19 check-in: resume refuses without --new-overlay when this repo's approved directory holds another run's copy but none for this run.
**Unblocked:** T1's fix round
**Answer (Hawthorne, review in the morning):** Option A. it only tightens resume, it keeps D-2 A's promise that a forged approval can't get through, and it costs one flag in a rare case
  To reverse: delete the one condition in cmd_resume (lib/hawthorne/session.sh) that looks for another run's copy, and its test cases (cost: a few lines and one new test file's cases; no state or file format changes)
**Why it matters now:** R9 lets a run forged overnight through plain `resume`, which D-2 A says can't happen. The fix narrows R9.
**Context:**
- The lead can write a new run file, the overlay and `current`. Resume finds no copy for that id and writes one from the live overlay (`lib/hawthorne/session.sh:222`). Shown by `.agent/review/repro-0-9-0-approve-r1-forged-current.sh`.
- The report tells the user to type `hawthorne resume` with no id (`lib/hawthorne/report.sh:56`). Moab takes the id from its own state file, also in `.agent/`.
- R9 names two honest cases: a run started before 0.9.0, and a copy that was removed.
**Options:**
  A. When this repo's approved directory holds another run's copy but has no directory for this run, refuse unless `--new-overlay` is given. Otherwise do as R9 says. A few lines. A run 0.8.3 started needs the flag if a 0.9.0 run came after it.
  B. Keep R9, print that no copy existed, and list it as a known limit.
**Recommendation:** A, because it keeps D-2 A's promise at the cost of one flag in a rare case. Confidence: medium.
  What would change it: resuming old runs after newer ones turning out to be common.
  If it turns out wrong: the refusal names the flag, and removing the check is one condition.
**Timeline impact:** A: none, it fits in this fix round. B: none.
