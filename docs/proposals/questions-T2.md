### D-6: Does `kit-status backlog add` with no `--size` refuse (R6) or default to `?` (design §3)?            [blocks: T2]  [reversible: yes]
**Why it matters now:** R6 and design §3 disagree, and T2's implementer must pick one. T2's tests don't decide it: they always pass `--size`, and refuse only an invalid one.
**Context:**
- requirements.md R6: "IF an add's kind, size or title is missing or invalid ... refuse with exit 2".
- design.md §3: the synopsis shows `[--size S|M|L|?]`, and "Defaults: `--size ?`, `--target none`, ...".
- T9's seed passes `--size` on every line (plan.md, T9), so the seed works either way.
- `?` already means "size unknown" (R5), so a default of `?` loses nothing.
**Options:**
  A. Default to `?` (design §3): a quick add from a lead needs fewer flags. The list shows `?` until someone sizes it.
  B. Refuse with no `--size` (R6 as written): every entry is sized on purpose, at the cost of one more flag.
  (C. defer: A, the design's default, and R6 reads "invalid" for size.)
**Recommendation:** A because `?` is already the explicit "not sized yet" value and design §3 spells out the defaults. Confidence: medium.
  What would change it: you want every entry sized when it's filed. If it turns out wrong: a one-line change in `lib/status/backlog.sh` and a new test file; entries already filed keep `?`.
**Timeline impact:** none for either option.
