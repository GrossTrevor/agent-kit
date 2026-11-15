# Decisions — core-verify

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-verify`.

### D-1: Does agent-verify parse a repo's verify config as KEY=value lines, as the hooks do, or source it as shell, as the web kit does?   [blocks: S2 T3-T4]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-14 by claude · **Decided:** 2026-11-14
**Answer (user):** A: parse. KEY=value lines with quotes and trailing comments, an optional `export `, the environment winning, and reserved names (PATH, LD_* and the rest of R7) refused; a line it can't parse is a warning naming it.
**Unblocked:** S2, T3-T4
**Why it matters now:** sourcing runs whatever a repo commits in its config, with the agent's rights, and can set `PATH`. Parsing breaks a config that uses shell (`$VAR`, commands).
**Context:**
- The web kit sources each config file (`lib/verify:56`). The hooks read them with a sed parse where the environment wins (`cfg_get`, `lib/common.sh:55-64`), so today the gate and verify can disagree on `BASE_BRANCH`.
- Both configs on this box are plain `KEY=value` lines (the web kit's and this repo's `.kit/verify.env`). Work repos' configs can't be seen from here.
**Options:**
  A. Parse: `KEY=value` with quotes and ` # comments`, an optional `export `, the environment winning, and reserved names (`PATH`, `LD_*` …) refused (R7). A line it can't parse is a warning naming it.
  B. Source, as today: no behaviour change. A repo can still run code, and a file still beats the environment.
**Recommendation:** A, because the gate and verify then read the same values, and config stays data. Confidence: medium.
  What would change it: a work repo whose config relies on shell expansion.
  If it turns out wrong: verify warns about that line on its first run, and MIGRATION.md says how to rewrite it.
**Timeline impact:** none either way.

### D-2: tasks.md's ten test-only tasks can't pass Hawthorne's per-task check. Make each id tests-then-code, keeping the 23 ids?   [blocks: S2a prep]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-15 by web-planner · **Decided:** 2026-11-15
**Answer (user):** A: keep the 23 ids, stages and order; each id is its own tests, then its code, with each former pair's work split by scope as plan.md lists. tasks.md's lines are updated to match. Chosen by the user at the 2026-11-15 afternoon check-in.
**Unblocked:** nothing else
**Why it matters now:** Hawthorne merges each task, then its verify and `agent-verify fast` must pass on the stage branch (skills/hawthorne/SKILL.md:109-113; `hawthorne task done` refuses a non-passing line, lib/hawthorne/run.sh:408). T1, T3, T5 … T20 leave a red test there by design ("red until T2"), and fast runs every `tests/test-*.sh`. T1 would fail three times and park, blocking the rest.
**Context:**
- tasks.md:22-113: ten pairs, tests in one id and code in the next. No other spec does this.
- Each Hawthorne task already runs the test-writer, then the implementer (SKILL.md:106), as core-hooks' plan does.
- campaign.md's stages name ids, not their contents.
**Options:**
  A. Keep the 23 ids. Split each pair's work by scope, so each id is its own tests and then its code. plan.md lists the split.
  B. Renumber into 13 test-and-code tasks: about 3h less over S2 (ten fewer verify cycles), but five tasks of 400-700 lines, bigger than any in S1, and campaign.md needs re-approval.
  C. Defer: S2a runs plan.md as written (A), while tasks.md still describes the old split.
**Recommendation:** A: ids, stages and status records stay, and tasks stay S1-sized, cheaper to retry and review. Confidence: medium.
  What would change it: S1-sized tasks proving slow tonight.
  If it turns out wrong: tonight's task times show it, and the check-in re-cuts S2b and S2c.
**Timeline impact:** A none (D-3 covers the fit); B about 3h less over S2; C none.

### D-3: S2a as staged (core-verify T1-T11) needs about 7 hours with its wrap-up. Move T8-T10 out, so S2a is T1-T7 and T11?   [blocks: S2a prep, campaign re-approval]  [reversible: costly]
**Status:** decided · **Raised:** 2026-11-15 by web-planner · **Decided:** 2026-11-15
**Answer (user):** A: S2a covers core-verify T1-T7 and T11; S2b covers T8 and T12-T19; S2c covers T9, T10 and T20-T23. "Python opt-in" and py's formatter move to S2c's exit criteria. campaign.md is edited to match and the user re-approves it (moab approve core-workflow). Chosen by the user at the 2026-11-15 afternoon check-in.
**Unblocked:** S2a, prep, campaign, re-approval
**Why it matters now:** campaign.md gives S2a T1-T11 in a 6-hour night. A run that goes over stops before its wrap-up (full verify, review, verifier), as S1 did, and S1b had to follow.
**Context:**
- S1 (`.agent/hawthorne/run-20261114T234958Z.json`): M tasks took 18-24 min, L 32-46, with fast at 3-9 min. Fast is ~10 min now and runs twice a task (journal, 08:37). S1b: 23 min startup, 32 min wrap-up.
- Estimate (a guess fitted to those): 18 min + 0.07 min a changed line per task, 20 min startup, 45 min wrap-up. T1-T11 under D-2 A: ~6.8h.
- T8 (js's other verbs), T9 and T10 (py) aren't needed for S2a's stamp-and-gate criterion.
**Options:**
  A. S2a T1-T7, T11 (~5.5h); S2b T8, T12-T19 (~5.5h); S2c T9, T10, T20-T23 (~3.6h). "Python opt-in" and py's formatter move to S2c's criteria.
  B. S2a T1-T6, T11 (~4.9h), and a fourth night for the rest.
  C. Keep T1-T11: the night checkpoints without its review; the check-in splits what's left.
**Recommendation:** A: each night fits with its wrap-up, and S2 stays three nights. Confidence: medium.
  What would change it: tonight's tasks averaging under 25 min.
  If it turns out wrong: S2a ends early or late, and the check-in moves T8 or T9 back.
**Timeline impact:** A none; B +1 night; C likely +1 night (S1b's pattern).
