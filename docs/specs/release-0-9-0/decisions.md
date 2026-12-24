# Decisions — release-0-9-0

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide release-0-9-0`.

### D-1: Does 0.9.0 ship the hawthorne skill's text for run notes, wip branches and action scripts?            [blocks: T2 (one Known limit's wording), the S9 prep]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-23 by planner · **Decided:** 2026-12-23
**Answer (user):** A. The user applies the hawthorne skill text and its render sums on main before prep, from an action script the lead writes (2026-12-24 check-in).
**Unblocked:** T2 (one Known limit's wording), the S9 prep
**Why it matters now:** core-0-9-0-report D-2 A put this text in 0.9.0, applied at S6's check-in. It wasn't applied, and only the user can apply it, before S9 is prepared. Without it, a lead learns `note`, `park --branch` and `# spec:` headers only from `hawthorne --help`.
**Context:** The four sentences are in `docs/specs/core-0-9-0-report/design.md`, "The skill's text". `skills/hawthorne/SKILL.md` last changed in 136283e (S2). It is a pinned source, so applying it also moves `tests/fixtures/render-0.4.0.sha256`, as 136283e, 7ee6736 and 5178b0a did this campaign. That brief named this fallback ("S9's check-in applies it instead, about 10 minutes"). This spec's design.md says no locked edit, because no S9 task needs one.
**Options:**
  A. The user applies the text and its sum on main before prep. T2 lists the commit with the other user edits and drops the Known limit. About 10 minutes.
  B. Ship without it. T2 says the skill doesn't mention the verbs in 0.9.0, and the check-in after S9 files a follow-up. This supersedes report D-2 A.
  C. Defer: B, the default the night takes.
**Recommendation:** A, because report D-2 A already chose this, at this cost. Confidence: medium.
  What would change it: no attended time before prep. If it turns out wrong: a test reading the skill fails at preflight; revert the one commit.
**Timeline impact:** A: about 10 minutes before prep. B and C: none.
