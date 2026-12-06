### D-1: Should `kit-info bug-report --cmd` run the failing command, or only read output the user pipes or names?   [blocks: T19, T20]  [reversible: yes]
**Why it matters now:** repo D-6 A asks for "the failing command's output" without saying how. Running it would let kit-info run a command the guards never see in command position; T19 and T20 differ by option.
**Context:**
- The guards judge a command by its position on the line (AGENTS.md, `HW_C`); inside a quoted argument it isn't there. Guess, not tested: `kit-info bug-report --cmd '<x>'` hides `<x>` from both guards.
- Reports come after a failure the user already saw (repo D-6), so the output exists.
**Options:**
  A. Never run it: `--cmd` is text; output comes from `--output-file` or stdin (`<cmd> 2>&1 | kit-info bug-report --cmd '<cmd>'`). A little more typing.
  B. Run it with `bash -c`. One step, but RD-6 becomes a guard row (+1 review, new guard cases).
  C. Defer: ship without `--cmd`; the default is A.
**Recommendation:** A because the guards keep seeing the command where they look. Confidence: high.
  What would change it: a guard that already refuses commands passed as arguments.
  If it turns out wrong: piping feels awkward; a run mode later is one flag and a guard review.
**Timeline impact:** A: none. B: about one more task and a review round. C: none.
