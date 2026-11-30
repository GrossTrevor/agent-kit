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
