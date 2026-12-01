### D-2: How should 0.6.2 redo the run guard's two narrowings (K-3), after 0.6.1's four failed rounds?            [blocks: T1, T2]  [reversible: yes]
**Why it matters now:** K-3 narrows the run guard. In 0.6.1 every fix round opened a hole that 0.6.0 refused, so the shape decides whether a fifth attempt can converge.
**Context:**
- core-0-6-1 D-5 and D-6: the holes came from deciding on a rewritten line (quoted text blanked by `hw_mask`, one directory chosen) and from a cap that allowed past 65 repeats.
- `hw_simple_command` (`lib/hawthorne/policy.sh:178-194`) already accepts only one plain command: no `$`, backtick, backslash, redirect or separator outside quotes.
- The repros survive as the four test files removed in 87e9762 (`git show 87e9762^:tests/test-hawthorne-guard-review-r3.sh` holds round 3's regression corpus). The review files themselves aren't on disk.
**Options:**
  A. A recognizer for one shape: a simple command starting with an unquoted `git`, at most `-C <path>`, then `commit` (also after one plain `cd <path> &&`). For it alone, read the words with quotes removed for the hook-skip and amend options, and compare the base only in the run's repos. Every other line keeps 0.6.0's raw-line rules, plus additive tightening.
  B. Tightening only: close 0.6.0's listed gaps and drop both narrowings. The two false refusals stay.
  (C. defer — K-3 moves to 0.7.0; the guard stays 0.6.0's.)
**Recommendation:** A because nothing inside quotes runs in that shape, so the narrowing can't reach text the shell executes. Confidence: medium.
  What would change it: round 1's review finding an A-shaped line that 0.6.0 refuses and A allows, other than the two intended cases. Then take B for this release.
  If it turns out wrong: the corpus test or the review shows it; removing the recognizer leaves B.
**Timeline impact:** A: none beyond K-3's planned +1 review. B: half a task less. C: 0.6.2 drops K-3.
