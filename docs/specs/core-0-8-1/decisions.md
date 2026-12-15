# Decisions — core-0-8-1

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-8-1`.

### D-1: How should 0.8.1 stop the SubagentStop gate asking a subagent to run the agent-verify the lead owns (B-116)?            [blocks: K-16, core-0-8-1 planning]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-15 by claude · **Decided:** 2026-12-15
**Answer (user):** A. Message only: one SubagentStop line telling a subagent whose brief gives verify to the lead to say so and stop. The gate decides as in 0.8.0. By the user.
**Unblocked:** K-16, core-0-8-1 planning
**Why it matters now:** K-16's requirement (R13) and design depend on it, and the planner needs one design. A wrong pick either keeps the collisions or narrows a gate in a patch.
**Context:**
- `hooks/kit-require-verify.sh`: SubagentStop is always gated; a block exits 2, and the subagent's second stop passes on `stop_hook_active`.
- B-116: a reviewer or test-writer told the lead owns verify still gets "Run: agent-verify fast", because the branch's changes count as changed source in its checkout.
- Locked `tests/test-kit-stop-gate.sh` pins an implementer's SubagentStop as blocked; `tests/test-kit-fail-closed.sh` uses agent_type `synthetic`. Neither pins the reviewer.
- AGENTS.md: fix rounds on guards have loosened what they fixed; a hook change gets +1 review either way.
**Options:**
  A. Message only: one SubagentStop line telling a subagent whose brief gives verify to the lead to say so and stop. The gate decides as in 0.8.0. Costs one extra turn per subagent.
  B. Exempt the kit's reviewer (agent_type equal to AGENT_REVIEWER) when its checkout has no uncommitted source change. No extra turn; narrows a gate; needs a probe of SubagentStop's input first.
  C. Defer B-116 to v0.9.0.
**Recommendation:** A because it fixes the collision without narrowing any gate in a patch. Confidence: medium.
  What would change it: the extra turn still producing agent-verify runs in the next campaign; then B in 0.9.0.
  If it turns out wrong: we'd see reviewer-run agent-verify logs in a run's checkout; adding B later is one task.
**Timeline impact:** none for A or C; B adds a probe and about half a task.

### D-2: Which one FAIL line should `kit-info health` print for TASK_SIZE_NOTE naming an unknown key, now that health_key_refs (K-15) reports every key?            [blocks: T4]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-15 by planner · **Decided:** 2026-12-15
**Answer (user):** A. health_key_refs empties the cache for every failing key but prints nothing for TASK_SIZE_NOTE, whose own check already reports it. By the user.
**Unblocked:** T4
**Why it matters now:** design.md's K-15, as written, fails a locked test, so T4's implementer can't land it unchanged, and only the user may edit a locked test.
**Context:**
- design.md "K-15" has health_key_refs print a FAIL for every failing key and says TASK_SIZE_NOTE's own check "is now never reached with a failing key". It is: `health_task_size` (`bin/kit-info:871-884`) reads the raw value and prints its own "holds {{" FAIL.
- Locked `tests/test-lean-keys-r1-0-8-0.sh:49-59` wants exactly one line naming TASK_SIZE_NOTE for `{{NOT_A_KEY}}` and `{{TASK_SIZE_NOTE}}`. The planner's prototype of the design on a scratch copy of HEAD: 38/46, 8 fail (two lines each).
- R11 asks for one FAIL line per affected key.
**Options:**
  A. health_key_refs empties the cache for every failing key but prints nothing for TASK_SIZE_NOTE, whose own check already reports it. Prototype: 46/46. One key named in code.
  B. health_key_refs reports TASK_SIZE_NOTE, and health_task_size prints nothing for a key it reported. More lines changed; the existing comment there changes.
  C. defer: T4 parks and B-108 moves to 0.9.0.
**Recommendation:** A because it keeps 0.8.0's line and the locked test as they are, with the smallest change. Confidence: high.
  What would change it: wanting the unknown key's name in TASK_SIZE_NOTE's line.
  If it turns out wrong: the review sees the line's text; moving to B is one small commit.
**Timeline impact:** none for A or B; C moves K-15 to v0.9.0.

### D-3: Run core-0-8-1 as /overstreet by day, or as one Hawthorne night?            [blocks: T1 to T8]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-15 by claude · **Decided:** 2026-12-15
**Answer (user):** A. /overstreet by day: T1 to T6, the user makes T7 when asked, then T8. By the user.
**Unblocked:** T1 to T8
**Why it matters now:** the work starts next, and the two modes need different preparation: a night needs prep, the overlay and your approval first.
**Context:**
- plan.md "Estimate": 16 points, about 6 h 30 to 10 h of agent time (core-0-8-0 S1 to S6: median 33 min a task; S7's release: 4 h 20). kit-status forecasts M2 on 2026-12-16.
- T7 is yours, mid-branch: the 8 render sums, after T3 and T6 are final and before `full` (plan.md "Needs attention" 2, 3). A run can't do it, so a night parks at T7 and T8 waits for the next day.
- The installed Hawthorne still has B-107 and B-95: the plan must be on main before prep, and a hung Codex is stopped by hand.
**Options:**
  A. /overstreet by day: T1 to T6, you make T7 when asked, then T8. Done today or tomorrow; needs you about four times (T7, review results, the merge).
  B. Hawthorne night for T1, T2, T4, T5 and T8, after T3, T6 and T7 by day first. Nobody waits overnight, but it costs a prep and a check-in, and T8's review lands in the morning.
  C. One night for everything: parks at T7, and the release slips to the night after (2026-12-17), missing M2.
**Recommendation:** A because T7 needs you mid-branch and the whole release fits in a day. Confidence: medium.
  What would change it: not being at the keyboard today (then B).
  If it turns out wrong: we'd see T8 waiting on you; switching to a night later loses nothing already merged.
**Timeline impact:** A: M2 2026-12-16 holds. B: M2 holds if prepped today. C: M2 slips about a day.
