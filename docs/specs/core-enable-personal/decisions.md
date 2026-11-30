# Decisions — core-enable-personal

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-enable-personal`.

### D-1: May the user add core-enable-personal's two template names to three locked tests before S7?   [blocks: core-enable-personal T7, T8]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-29 by claude · **Decided:** 2026-11-29
**Answer (user):** A: the user adds ADDED_060=(PROJECT_NOTES_FILE NOTES_IN_AGENTS) to the three locked tests and their forward checks before S7's prep.
**Unblocked:** core-enable-personal T7, T8
**Why it matters now:** T8 puts `{{PROJECT_NOTES_FILE}}` and `{{?NOTES_IN_AGENTS}}` into onboard, spec and the
implementer, and three locked tests refuse any name they don't list, so T8's `fast` fails and the run parks it.
**Context:**
- The forward-only lists: `ADDED_050` in `tests/test-pipeline.sh:87`, `test-pipeline-ship.sh:399` and
  `test-pipeline-agents.sh:390`, read over agents, spec, ship, verify, onboard and formal-model.
- core-pipeline-places D-2 A made the same edit for 0.5.0's five names, by the user, at a check-in.
- AGENTS.md: an approved edit to a locked test is the user's, made at the check-in before the night that needs it.
**Options:**
  A. Before S7's prep, the user adds `ADDED_060=(PROJECT_NOTES_FILE NOTES_IN_AGENTS)` to the three files and to each
     forward check. Defaults render byte-identical. About 10 minutes.
  B. No template names: onboard tells the agent to look the file up at run time. The default renders change, so the
     render fixture changes and the Definition of done gets a new exception. T8 grows.
  C. Defer: T7 and T8 park, and 0.6.0 ships without a notes-file key in the templates.
**Recommendation:** A, because it is the D-2 A pattern, forward-only, and keeps every default render. Confidence: high.
  What would change it: the user would rather not edit locked tests again this campaign.
  If it turns out wrong: the lines come out in 0.6.1 with the names.
**Timeline impact:** A: 10 minutes at the check-in. B: about 30 min more in S7. C: none, minus R4.

### D-2: After a core sync, should a gitdir repo whose hook is an older core render still FAIL health?   [blocks: nothing in S7; the work kit's first sync after 0.6.0]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-29 by planner · **Decided:** 2026-11-30
**Answer (user):** A: as written, a gitdir repo whose hook is an older core render FAILs health; ADAPTER.md gives the by-hand refresh (delete the core's hook, re-run enable). Decided at S6c's check-in.
**Unblocked:** nothing in S7, the work kit's first sync after 0.6.0
**Why it matters now:** with `ENABLE_PRECOMMIT=gitdir` and no earlier hook, enable writes the core's rendered hook as
`<git dir>/hooks/pre-commit`. Health passes only while that file is byte-identical to the current render (R8). The
next sync that changes `templates/repo/pre-commit` turns every such repo into a health FAIL, which stops
`moab preflight`, and enable never overwrites the file.
**Context:**
- R8 and design §4: PASS only for the byte-identical hook or R6's line (requirements.md R8).
- Enable writes only what's missing (`tools/kit-enable.sh:9`); R7 forbids overwriting an existing hook.
- `hookspath` (0.5.0) keeps an old `.githooks/pre-commit` too, but health doesn't check it, so it goes stale without a
  word (`bin/kit-info`, `cmd_health`).
- Moab preflight turns each health FAIL into a FAIL (`lib/moab/stage.sh:242-244`).
**Options:**
  A. As written: FAIL, and ADAPTER.md gives the by-hand refresh (delete the core's hook, re-run enable). Fail-closed.
  B. Health WARNs "an older core hook" when the file carries the core hook's header line. Weaker: that header is easy
     to copy.
  C. Defer: A until the work kit has synced once.
**Recommendation:** A, because F-5 says the guard is never silently absent, and a stale guard is still a guard the user
must look at. Confidence: medium.
  What would change it: the work kit syncs often enough that the FAIL becomes noise.
  If it turns out wrong: the morning after a sync, preflight FAILs; B is a few lines in 0.6.1.
**Timeline impact:** none for S7 under any option; B adds about 20 min to a later stage.

### D-3: May the user add ADDED_060 to a fourth locked test, tests/test-pipeline-skills.sh, so the spec skill can name {{PROJECT_NOTES_FILE}}?   [blocks: core-enable-personal T8 (feat)]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-30 by hawthorne · **Decided:** 2026-11-30
**Answer (user):** A, at S7's check-in, 2026-11-30: the user applies the 2-line ADDED_060 edit to tests/test-pipeline-skills.sh on main before S7b's prep, as D-1 A did; T8 runs in S7b and ships all of R4.
**Unblocked:** core-enable-personal T8 (feat)
**Why it matters now:** T8's spec-skill line can't land. With `skills/spec/SKILL.md:51` naming `{{PROJECT_NOTES_FILE}}`, the locked `tests/test-pipeline-skills.sh` fails, so `agent-verify fast` can't pass.
**Context:**
- `tests/test-pipeline-skills.sh:273-285` checks that the spec, verify and formal-model sources name only keys from its own TABLE. It has no ADDED_050 or ADDED_060 list (read 2026-11-30). D-1 A covered only `test-pipeline.sh`, `-ship.sh` and `-agents.sh`.
- In the T8 test-writer's reference (the seven template lines), every other `tests/test-pipeline*.sh` passes, along with test-slot-templates, test-steps-docs and the three install tests. Only this check fails: `got: PROJECT_NOTES_FILE`.
- R4 and design §5 name `skills/spec/SKILL.md:51`. A line that doesn't use the key can't stay byte-identical by default and still name the notes file.
- The edit is 2 lines, ready as a patch: `.agent/tmp/core-enable-personal-T8-skills-locked-edit.patch` (made with `git diff --no-index`, so fix its `b/` path or copy the 2 lines by hand). shellcheck passes, and it gives 216/216 on the reference.
- T8's test is committed on `worktree-agent-a50cf0ef077c6e130` (cd3cbfe, `tests/test-pipeline-notes-file.sh`, 41 of 115 fail now, 0 on the reference); the seven template lines are in `.agent/tmp/core-enable-personal-T8-reference.patch`. Parked by the S7 run.
**Options:**
  A. At the next check-in, the user applies the patch (as with D-1 A), and T8's feat runs the next night. All of R4 ships.
  B. Leave spec:51 alone: T8 changes onboard and implementer only. R4 ships partly. The committed T8 test expects spec:51, so a replacement test file is needed (test-writer, new file).
  C. Defer: T8's feat parks. T2-T6 and the release still run, and the release notes say R4 didn't ship.
**Recommendation:** A, because it's the same forward-only exception D-1 A already approved, and the names are the same. Confidence: high.
  What would change it: the user wanting the spec skill free of kit keys. If it turns out wrong: revert the patch's 2 lines.
**Timeline impact:** A: T8's feat slips one night. B: none, but R4 is partial. C: R4 moves to a later release.

### D-4: Should health FAIL, not WARN, when a gitdir repo's companion `<KIT_NAME>-pre-commit` isn't the current render?   [blocks: S7B-5's fix]  [reversible: yes]
**Status:** decided-by-hawthorne · **Raised:** 2026-11-30 by hawthorne · **Decided:** 2026-11-30
**Answer (Hawthorne, review in the morning):** Option A. it only tightens health, and matches D-2 A (a stale render at E FAILs) and enable's own refusal of a differing companion.
  To reverse: turn the companion FAIL lines in bin/kit-info health_precommit back into WARNs (option B or C) and drop the new test file's companion cases. (cost: about 20 minutes and a new test file; kits that saw the FAIL go back to a WARN.)
**Unblocked:** S7B-5's fix
**Why it matters now:** when E runs the companion, health only WARNs on what the companion holds, so any executable
there (an `exit 0`) passes. This fails open on R8's intent (repro S7B-5).
**Context:** plan.md Settled, "Health": the two WARNs "only add". D-2 A (decisions.md): a stale render at E FAILs,
because "a stale guard is still a guard the user must look at". bin/kit-info:375-377. Enable refuses a companion
that differs (tools/kit-enable.sh:142), but health doesn't.
**Options:**
  A. FAIL when the companion is missing, not executable, or not the current render, the same as D-2 A for E. The
     refresh is the same by hand (delete it, re-run enable). This also closes the missing-companion case, now a WARN.
  B. FAIL only when it is missing or not executable; WARN when it differs. A tampered companion still passes.
  C. Defer: keep the WARN and list it as a 0.6.0 known limit.
**Recommendation:** A, because it matches D-2 A and enable's own refusal. Confidence: medium.
  What would change it: the work kit syncs often and finds the FAIL noisy. If it turns out wrong: preflight FAILs
  after a sync; B is a one-line change.
**Timeline impact:** A or B: about 20 min in the fix round. C: none.

