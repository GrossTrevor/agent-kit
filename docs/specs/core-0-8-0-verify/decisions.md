# Decisions — core-0-8-0-verify

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-8-0-verify`.

### D-1: What target dates should core-0-8-0-verify's two milestones have?            [blocks: spec approval]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-09 by lead · **Decided:** 2026-12-09
**Answer (user):** A: M1 2026-12-10, M2 2026-12-12. By the user.
**Unblocked:** spec approval
**Why it matters now:** `kit-status` forecasts and flags overdue milestones from these dates, and the spec can't be approved with targets nobody chose.
**Context:**
- requirements.md "## Milestones": M1 spec approved with the S1 fixture lines in place; M2 merged into main after the guard task's own review round.
- roadmap-1-0 D-5 A: six one-night stages, S1 first; v0.8.0 earliest about 2026-12-16 against the roadmap's 2026-12-14 estimate.
- T2 changes a guard, so its fix round gets a review of its own (AGENTS.md, "Rules for changes"); 0.7.0's reviews each took about a day.
**Options:**
  A. M1 2026-12-10, M2 2026-12-12: S1 runs the night of 2026-12-10, review and the guard's extra round by day on 2026-12-11 and 2026-12-12.
  B. M1 2026-12-10, M2 2026-12-11: assumes the guard's extra round finds nothing.
  C. No dates: both milestones target none; no forecast and no overdue flags.
**Recommendation:** A because it matches the D-5 plan and budgets the guard's extra round. Confidence: medium.
  What would change it: S1 not running on 2026-12-10 (then every date moves a day).
  If it turns out wrong: `kit-status` shows M2 at risk; edit the table's targets.
**Timeline impact:** none for any option; the dates only describe the plan.

### D-2: Should SCAN_EXCLUDES_UNTRACKED also go into the gitleaks allowlist of full's scan of branch commits, as C-23's wording says?            [blocks: T5, T6]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-09 by lead · **Decided:** 2026-12-09
**Answer (user):** A: semgrep (full and audit) and audit's working-tree gitleaks only; never full's gitleaks scan of branch commits. By the user.
**Unblocked:** T5, T6
**Why it matters now:** T5's tests and T6's code differ by option, and S1 runs them.
**Context:**
- The 0.4.0 plan's C-23: the key is "added to semgrep's excludes and the gitleaks allowlist, only for paths git doesn't track" (`~/kits/core-0.4.0-plan.md`, tier 2).
- `full` runs `gitleaks git` over the branch's commits (lib/verify/scan.sh:200-201): an untracked path is in no commit, so an allowlist entry there can only ever hide a file that was committed on the branch and later untracked or deleted.
- `audit` runs `gitleaks dir` over the working tree (lib/verify/audit.sh:61), where untracked build output is scanned and the entry removes real noise.
- semgrep scans untracked, not-ignored files in `full` (lib/verify/scan.sh:110-120).
**Options:**
  A. semgrep (`full` and `audit`) and `audit`'s working-tree gitleaks only; never `full`'s commit scan.
  B. Everywhere, as C-23 says: also `full`'s commit scan, which can then hide committed history under an item.
**Recommendation:** A because it keeps the narrowing to what the key exists for (untracked files on disk) and adds no way to hide committed content. Confidence: high.
  What would change it: a kit whose gitleaks commit scan flags untracked paths (it can't, as far as the code reads).
  If it turns out wrong: adding the commit scan later is one call site in lib/verify/scan.sh.
**Timeline impact:** none for either option.
