# Decisions — core-0-9-0-notify

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-9-0-notify`.

### D-1: How much of IA-14 (action-notify) lands in tonight's S6?            [blocks: T3, T4, the plan]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-21 by spec · **Decided:** 2026-12-21
**Answer (user):** A: tonight the sender, the Notification hook behind NOTIFY_ACTIONS, and halftime; the Your turn and test-edit pushes go to the backlog for 0.9.1. Decided by the user at the 2026-12-22 check-in.
**Unblocked:** T3, T4, the plan
**Why it matters now:** IA-14 is size M, and S6 also carries K-11 and FB-5. If the whole design goes in, two existing hooks change, and each change needs its own review round. That could spill past one night.
**Context:**
- The INBOX.md 14 design has five pushes: approval or input (Notification hook), the Stop hook's "Your turn", the test guard's "Test edit needs your OK", Hawthorne halftime, and the finish push (which the stop heartbeat already sends).
- The noise is `idle_prompt` from your own unmatched hook in `~/.claude/settings.json`. A matched kit hook fixes it.
- The Stop gate and the test guard are guards. Changing either is "+1 review" (AGENTS.md).
**Options:**
  A. Tonight: the sender (tag, fixed texts, dedupe, log), the Notification hook behind `NOTIFY_ACTIONS`, and halftime. "Your turn" and the test-edit push go to the backlog for 0.9.1. This is one +1-review task.
  B. All of IA-14: adds two more guard changes, and S6 likely spills to a second night.
  C. Sender and halftime only. The hook goes to the backlog, so the noise stays.
**Recommendation:** A, because it ends the noise and fits a night. Confidence: medium.
  What would change it: if "Your turn" is the push you miss most, then B, with a spare day.
  If it turns out wrong: the two pushes come in 0.9.1, and nothing is undone.
**Timeline impact:** A: none. B: likely one more night. C: none.

### D-2: Besides refusing `set phase approved`, should an agent also be refused stepping a spec out of `drafting` to any other phase?            [blocks: T1]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-21 by spec · **Decided:** 2026-12-21
**Answer (user):** A: refuse set phase approved, and any step out of drafting, while CLAUDECODE is set. Decided by the user at the 2026-12-22 check-in.
**Unblocked:** T1
**Why it matters now:** T1 builds the refusal. If only `approved` is reserved, an agent can skip it with `set phase planned`. Hawthorne's preflight accepts any phase but `drafting` (lib/hawthorne/run.sh:262-266), so FB-5's gate could be stepped around.
**Context:**
- Both refusals key on `CLAUDECODE`, as `moab approve` does. `tests/lib.sh:10` unsets it, so the 84 locked set-ups that run `set … phase approved` keep passing.
- The planner runs `set phase planned` only after the user approves, so nothing legitimate is refused.
- `kit-status mark <slug> approved` is new and is the user's step. A run's lead can't run `kit-status mark` (policy.sh:124).
**Options:**
  A. Refuse both: `set phase approved`, and any step out of `drafting` while `CLAUDECODE` is set.
  B. Refuse `approved` only: the narrowest reading of FB-5, leaving the `planned` route open.
**Recommendation:** A, because otherwise the gate has an obvious way around it. Confidence: high.
  What would change it: a flow where an agent legitimately moves a drafted spec forward, but I found none in the skills or agents.
  If it turns out wrong: an agent meets a refusal that names your command, and a one-line change relaxes it.
**Timeline impact:** none, for either option.

### D-3: Do you also edit six locked assertions in four test files at this check-in, so T3 can register the Notification hook with the web mock setting NOTIFY_ACTIONS, as R21 says?            [blocks: T3, T4, T5]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-21 by planner · **Decided:** 2026-12-21
**Answer (user):** A: the user makes all nine locked edits at the 2026-12-22 check-in, on the S6 stage branch (the fixture lines would turn main red until T3), and the chain runs T3, T4, T1, T2, T5.
**Unblocked:** T3, T4, T5
**Why it matters now:** Any new core registry entry on the Notification event turns locked assertions red, whether or not the web mock sets the key. design.md's Locked edits names none, so T3 would park at its first verify, and T4 and T5 wait on it.
**Context:**
- Simulated on a scratch copy of HEAD: red are test-kit-hooks-health.sh:41, test-install-settings.sh:335 and :337, test-install-onfailure.sh:123-124 and :154, and test-install-hooks.sh:249. With plan.md's exact edits, all four files pass.
- Leaving the web mock unset turns test-install-hooks.sh:145 and five checks of test-install-review-s4c.sh red instead (read, not run).
- Campaign Scope limits: a locked edit is yours, made at the check-in before the stage.
**Options:**
  A. Make plan.md's six edits on main now, with design.md's three: spec unchanged, about 10 minutes.
  B. Both mocks set NOTIFY_ACTIONS (R21 amended): five edits; the locked installer tests lose their key-unset case.
  C. Defer: T3 lands without the registry entry, so the noise stays until 0.9.1; T4 still runs.
**Recommendation:** A, because it keeps the approved spec, and each edit is the same check narrowed to the kit's group or widened by one name. Confidence: high.
  What would change it: wanting no locked edit beyond design.md's three; then C.
  If it turns out wrong: T3's test-writer finds another red locked line, and T3 parks naming it; nothing merges.
**Timeline impact:** A and B: none. C: the hook moves to 0.9.1.
