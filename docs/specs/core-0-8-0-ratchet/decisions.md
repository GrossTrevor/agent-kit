# Decisions — core-0-8-0-ratchet

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-8-0-ratchet`.

### D-1: Should the ratchet keep agents off its baseline without new guard code, or add the baseline to the guards?            [blocks: plan, tonight's S3]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-11 by lead · **Decided:** 2026-12-11
**Answer (user):** A: no guard code. The baseline is read only from the merge-base, a branch change to it is a Needs attention line, and --accept is user-only. No +1 review task. By the user, 2026-12-11.
**Unblocked:** tonight's S3
**Why it matters now:** a guard change is +1 review, and the journal says a guard takes 3+ rounds. That decides whether S3 fits tonight and merges by 2026-12-13.
**Context:** fast reads the baseline only from the merge-base (R5), so an agent's edit on its branch changes nothing it runs. The change report flags the edit (R12), and `--accept` refuses inside Claude Code (R10). The web mock already protects `.kit/*` in runs (`tests/mocks/web/kit/adapter.conf:27`). Gap: a commit straight onto the base branch (design §6), which the workflow never makes.
**Options:**
  A. No guard code: the merge-base read, the Needs attention line and the user-only `--accept`. Fits one night, with no extra review rounds.
  B. A, plus `agent-verify ratchet --accept` on the core's forbidden list and the baseline in the edit guard's built-in list. Closes the base-branch gap, but needs +1 review with day rounds.
  C. defer: A by default.
**Recommendation:** A, because the merge-base read already makes an agent's edit inert, and B's rounds would move M2. Confidence: medium.
  What would change it: a kit whose agents commit on the base branch.
  If it turns out wrong: a review finds a path where the branch's baseline is read. We'd add B in v0.9.0, at about one day.
**Timeline impact:** A: none. B: M2 moves by one to two days.

### D-2: Which milestone dates should core-0-8-0-ratchet have?            [blocks: plan]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-11 by lead · **Decided:** 2026-12-11
**Answer (user):** A: M1 spec approved and planned 2026-12-11; M2 merged into main 2026-12-13. By the user, 2026-12-11.
**Unblocked:** plan
**Why it matters now:** kit-status forecasts against M2, and the planner sizes tonight's stage by it.
**Context:** campaign core-0-8-0 runs S3 tonight, 2026-12-11 (D-5 A), stacked on S1 if S1 isn't merged. S1's M2 is 2026-12-12 (core-0-8-0-verify D-1 A). Review rounds run by day after a night.
**Options:**
  A. M1 "spec approved and planned" 2026-12-11; M2 "merged into main" 2026-12-13, a day after S1's merge, for review rounds.
  B. M1 2026-12-11; M2 2026-12-12, the same day as S1. That leaves no room for a fix round.
  C. defer: no dates, so kit-status shows no forecast.
**Recommendation:** A, because S3 stacks on S1 and can't merge before it, and one review round by day is normal here. Confidence: high.
  What would change it: S1 merging this afternoon.
  If it turns out wrong: kit-status shows M2 at risk. Moving it costs one decision.
**Timeline impact:** A: none for the campaign. B: none, but M2 is likely missed.
