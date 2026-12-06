### D-3: R33 keeps every output 0.6.2's when no new input is present, but six rows change outputs without one. Which wins?   [blocks: review, T24]  [reversible: yes]
**Why it matters now:** the reviewer and Codex read R33 as written and would flag intended rows as regressions; T24's notes must say which changes are meant.
**Context:**
- R33's new inputs: the two columns, the three keys, a repo log, a `READY —` qualifier, `--all`.
- With none present: an answer unblocks a task (R9); init parks it, `questions` grows (R10, R11); an untracked spec's detail exits 0, not 2 (R17, `lib/status/render.sh:20`); a hand-blocked task puts a milestone at risk (R23); a pr-open spec "needs reviewers" (R26).
- No locked test pins the old output of any of these (planner's grep of `tests/`), so the locked-test clause holds either way.
**Options:**
  A. The specific rows win; R33 covers what no row changes. T24 names the six as behaviour changes.
  B. Gate the six behind a key or flag: names the spec lacks (campaign "Must park"), about two more tasks.
  C. Defer: the run follows A.
**Recommendation:** A because each row states its change, and the locked tests hold. Confidence: high.
  What would change it: a kit script relying on exit 2 from `kit-status <slug>` for an untracked spec.
  If it turns out wrong: that script misreads exit 0; R17 moves behind a flag in a patch.
**Timeline impact:** A, C: none. B: about two tasks, up to a night.
