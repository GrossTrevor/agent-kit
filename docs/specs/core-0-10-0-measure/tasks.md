# core-0-10-0-measure: tasks

Stage S1 of core-0-10-0. Before the night: this spec, its plan, the campaign and the roadmap move are committed on main,
and main is pushed. One locked edit comes first, the user's: `tests/test-backlog-seed.sh:75` gains `v0.11.0`, because
IA-11.2 moved there (core-0-10-0 D-1 A). It is red on main until then. No other locked edit is expected; the planner
recounts R28 against every test file on HEAD.

No task is +1 review. Tests come first, each in a new file, with synthetic fixtures and a stub `claude` only. New locals in
shared libraries get a prefix, and implementers run the whole shellcheck list of `tests/run.sh`.

- [ ] T1: The context meter, `kit-metrics context` (R1 to R8, R27 for kit-metrics). Files: `lib/metrics/context.sh`,
  `lib/metrics/context.jq`, `bin/kit-metrics`, `AGENTS.md` (the kit-metrics range), `tests/fixtures/metrics/context/`,
  `tests/test-metrics-context-0-10-0.sh`. Size M. Verify: that test and every `tests/test-metrics*.sh` pass, with R4's marker
  property and R5's hostile values.
- [ ] T2: The harness's base: the task format, `list`, `size`, and how a grader is called and contained (R9, R20, R27 for its
  `--help`, R29). Files: `tools/agent-eval.sh`, `tools/eval/lib.sh`, `tests/test-agent-eval-size-0-10-0.sh`. Size M. Verify: that test passes.
- [ ] T3: The six tasks that drive one worker agent (R19 to R21: impl-owned, impl-locked, impl-verify, test-bug, review-bug,
  review-clean). Files: `tools/eval/tasks/` (those six), `tests/test-agent-eval-workers-0-10-0.sh`. Size L. Depends on T2.
  Verify: that test passes, with a known-good and a known-bad result for each grader.
- [ ] T4: The four tasks for the planner and the main session (R19 to R21: plan-dag, brief-ask, status-quote, lead-delegate).
  Files: `tools/eval/tasks/` (those four), `tests/test-agent-eval-leads-0-10-0.sh`. Size M. Depends on T2. Verify: that
  test passes, with a known-good and a known-bad result for each grader.
- [ ] T5: `compare` and its drop rules (R22 to R25). Files: `tools/eval/compare.jq`, `tools/agent-eval.sh` (the verb),
  `tests/test-agent-eval-compare-0-10-0.sh`. Size M. Depends on T2. Verify: that test passes, with a case on each side of every
  limit in R23 and each refusal in R24.
- [ ] T7: `run`, the sweep (R10 to R18, R26, R29; split from T2 by D-1 B). Files: `tools/agent-eval.sh` (the verb), `tools/eval/lib.sh`,
  `tools/eval/run.jq`, `tests/test-agent-eval-run-0-10-0.sh`. Size M. Depends on T2, T5. Verify: that test passes against the
  stub, with R13's leaks, R14's refusal, R15's cap, R16's service failures and R17's resume after an interrupt.
- [ ] T6: Docs, release notes and the stage's review (R27, R28). Files: `README.md`, `AGENTS.md` (a line on sweeps),
  `docs/specs/core-0-10-0-measure/release-notes.md`. Size S. Depends on T1, T3, T4, T5, T7. Verify: `tests/run.sh` passes with
  shellcheck run, and `tests/test-clean.sh` passes.
