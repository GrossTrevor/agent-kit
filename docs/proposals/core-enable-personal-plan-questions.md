One brief from the core-enable-personal planner (docs/specs/core-enable-personal/plan.md, "Needs attention" 4),
written here because the plan was made in a linked worktree. File it with
`kit-status decision add core-enable-personal --file <this file> --by planner`; D-2 is the id kit-status will assign if
nothing else is filed first. It blocks nothing in S7: the plan is written to the default (A), which is the spec as
written, so the run builds A and the user can answer it at the check-in after S7.

### D-2: After a core sync, should a gitdir repo whose hook is an older core render still FAIL health?   [blocks: nothing in S7; the work kit's first sync after 0.6.0]  [reversible: yes]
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
