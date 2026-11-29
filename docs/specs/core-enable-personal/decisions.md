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
