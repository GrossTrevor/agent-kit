### D-1: Is the new refusal of raw `git rebase` in runs on for every kit, or only with `RUN_FOLD_FIXUPS=on`?   [blocks: core-hawthorne-fold T3, T4; the campaign's Definition of done]  [reversible: yes]
**Why it matters now:** T3's tests and T4's entry differ, and so does the campaign's list of default behaviour changes.
**Context:**
- Today a run refuses `git rebase` only on the base (`lib/hawthorne/policy.sh:166`), so an overlay rule can allow a
  raw rebase on a ship branch, past every check the fold makes (audit item 2).
- Repo D-3 A: "raw rebase refused in runs". campaign.md Scope limits allow exactly this change.
- The Definition of done lists the default-behaviour exceptions (C-19's floor, three locked edits). A refusal for every
  kit would join them; campaign.md changes, and you re-approve it.
- No locked test pins `git rebase` as allowed (grep of `tests/`, 2026-11-29).
**Options:**
  A. Every kit, named in CHANGELOG as a tightening, and added to the Definition of done's exceptions.
  B. Only with `RUN_FOLD_FIXUPS=on`. Defaults stay as 0.5.0, and kits that don't fold keep the hole.
  C. Defer: B.
**Recommendation:** A, because it only narrows, and C-19's D-1 A took the same line. Confidence: high.
  What would change it: a kit whose runs rebase on purpose.
  If it turns out wrong: such a run parks on the refusal; B is one condition in `policy.sh`.
**Timeline impact:** none for any option.
