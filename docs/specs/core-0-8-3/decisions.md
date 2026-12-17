# Decisions — core-0-8-3

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-8-3`.

### D-1: When should 0.8.3 land, and does it go before v0.9.0?   [blocks: the v0.8.3 roadmap rows, milestone M2]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-16 by lead · **Decided:** 2026-12-17
**Answer (user):** A. Before v0.9.0, target 2026-12-17: rows K-22 (B-141), K-23 (B-142) and REL-0.8.3, with a v0.8.3 milestone. By the user.
**Unblocked:** the v0.8.3 roadmap rows, milestone M2
**Why it matters now:** the roadmap has no v0.8.3 section. Its rows, its milestone and v0.9.0's start all follow from this.
**Context:**
- v0.9.0 is targeted at 2026-12-19 (docs/specs/roadmap-1-0/requirements.md, Milestones), and its campaign runs under the Stop gate these two entries weaken (B-141, B-142).
- The web kit installed here isn't exposed to B-142: its `FINGERPRINT_EXCLUDE` doesn't match the empty string (probed 2026-12-16). B-141 needs a file name that isn't valid UTF-8.
- 0.8.2 had seven tasks and took from 2026-12-15 to 2026-12-16 with two review rounds. This has four tasks.
- D-8 and D-10 of roadmap-1-0 set the pattern: rows in tasks.md and plan.md, and a milestone.
**Options:**
  A. Before v0.9.0, target 2026-12-17: rows K-22 (B-141), K-23 (B-142) and REL-0.8.3, with a v0.8.3 milestone.
  B. Before v0.9.0, no date: the same rows, milestone target `none`.
  C. After v0.9.0: its campaign runs on 0.8.2, with both holes open.
**Recommendation:** A because the work is small and it closes the gate before unattended nights rely on it. Confidence: high.
  What would change it: you want v0.9.0 to start at once (then C; this machine's exposure is low).
  If it turns out wrong: the date is a one-line edit.
**Timeline impact:** A and B: v0.9.0 starts up to a day later (a guess from 0.8.2's pace). C: none now.
