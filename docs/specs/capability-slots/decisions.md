# Decisions — capability-slots

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide capability-slots`.

### D-1: Should an invalid e2e config fail `agent-verify full` and `kit-info health`, or only `agent-verify e2e`?   [blocks: capability-slots T1, T3, T5]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-14 by claude · **Decided:** 2026-11-14
**Answer (user):** A: take the recommendation. An invalid e2e config fails `agent-verify e2e` and `full`, and `kit-info health` FAILs on it too, so no night starts on a broken config.
**Unblocked:** capability-slots, T1, T3, T5
**Why it matters now:** the campaign calls `none` without a reason, or `custom` without a command, "an error", but not where. If health misses it, a night can start on a broken config and park every task.
**Context:**
- S3 exit criteria (campaign.md). D-20 keeps an unset slot a report, not a fail.
- `full` gates a finished spec. Health runs `fast`, not `full`, on the base (ADAPTER.md, Health).
- Moab's preflight and Hawthorne's start read health. Campaign "Must park" includes Moab/Hawthorne behaviour changes. The new FAIL fires only on a new, invalid config, so existing tests stay green (guess; T1 confirms).
**Options:**
  A. `e2e` and `full` fail, and health FAILs too: no night starts on it. One more health check.
  B. Only `e2e` fails; `full` and `diff` list it under Needs attention. A broken config rides along until `e2e` runs.
  C. `e2e` and `full` fail; health unchanged. A night started on it parks every task.
  (D. defer: the night builds A.)
**Recommendation:** A because the fix is one config line, and catching it before a night is cheapest. Confidence: medium.
  What would change it: wanting health to know nothing about repo config. If it turns out wrong: drop the health line; `full` still fails.
**Timeline impact:** none; A adds about 15 lines to T3.
