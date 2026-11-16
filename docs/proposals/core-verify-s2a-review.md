# core-verify S2a review: open questions (unfiled)

From the S2a review of `ship/core-workflow-s2a-core-verify` (Hawthorne run 20261115T213434Z, web-reviewer with a Codex
second opinion; full review in `.agent/review/ship/core-workflow-s2a-core-verify.md`, repros beside it). The run
parked these for the morning rather than deciding them: D-c adds a plan-line kind the spec doesn't name, D-b touches
core-hooks' frozen `lib/common.sh`, and D-a changes what counts as covered. The lead files them with
`kit-status decision add core-verify --file <brief> --by reviewer`; kit-status assigns the real ids.

Review findings 1, 2, 4 and 5 were fixed in this run (`fix(review)`, `tests/test-verify-review-fixes.sh`). Finding 3
(`JS_FAST_CMD` skipped by `SKIP=test`, `lib/stacks/js.sh:146`, repro `r6-js-fast-cmd-skipped-by-test.sh`) stays open
until D-c is decided.

### D-a: Does a module that applies but answers `plan <mode>` with exit 3 (or plans no step) still "cover" its targets?            [blocks: T6 follow-up, T22]  [reversible: yes]
**Why it matters now:** today such a module makes changed files under its targets count as checked. The run prints
`PASS (nothing to check)` and writes the stamp, though nothing ran (repro `r3-plan-exit3-covers.sh`: `pkg/b.txt` changed,
no `untested:`). That is the "untested passing quietly" that R15 exists to stop.
**Context:** R13 says files outside every target "that an enabled stack module **checked**" (requirements.md). design.md's
coverage says "under a target directory of a module that **applied**", and its verb table allows `plan` to exit 3. In the
code, `av_note_applied` runs before the plan (stacks.sh). js never exits 3 for `plan fast|full`, so only kit modules hit
this.
**Options:**
  A. Cover only after a plan exits 0 and runs at least one step: exit 3, or a plan with no step, leaves the files untested. Small change in stacks.sh, plus a graph test.
  B. Keep the design's "applied": no change, and kit modules must emit `untested` themselves.
  C. Defer: B stays.
**Recommendation:** A, because R13's wording and R15's intent both point there. Confidence: medium.
  What would change it: a kit module that legitimately applies with nothing to run on every change.
  If it turns out wrong: noisy `untested:` counts on such a module, undone by reverting one condition.
**Timeline impact:** none (about 10 lines and a test, in S2b).

### D-b: `export KEY=value` lines: the driver reads them (D-1), but the hooks' `cfg_get` ignores them. Which side changes?            [blocks: none in S2a; core-hooks follow-up]  [reversible: yes]
**Why it matters now:** with `export PROTECTED_TESTS=…` or `export BASE_BRANCH=…`, the driver uses the value, while the
guards and the Stop gate (`cfg_get`, `lib/common.sh:55-64`) see nothing. Test protection is then silently off, and the
gate's "nothing changed" base differs. Repro: `r5-export-line-disagrees.sh` prints `develop|checks/*.t` for the driver
and `|` for cfg_get.
**Context:** D-1 (A) chose "an optional `export `". design.md promises that the gate and the driver agree on
`BASE_BRANCH`, `PROTECTED_TESTS` and `VENDORED_PATHS`. `lib/common.sh` belongs to core-hooks and is frozen in S2
(plan.md). The stamp is unaffected: the fingerprint doesn't depend on the base.
**Options:**
  A. Teach `cfg_get` the same parse (`export`, trailing-space trim), in a core-hooks follow-up task. The hooks then match D-1.
  B. The driver warns on `export ` lines and ignores them. This reverses part of D-1, and the user decided D-1.
  C. Defer: the mismatch stays, and nobody is told.
**Recommendation:** A, because D-1 is decided and the fix is one sed in `cfg_get`. Confidence: medium.
  What would change it: the user preferring a single parser that the hooks also call (a bigger refactor).
  If it turns out wrong: little lost, since both parsers are small.
**Timeline impact:** A: one small task outside S2 (core-hooks). B: none. C: none.

### D-c: Which plan-line kind should js use for `JS_FAST_CMD`, which must run whatever SKIP says and still count as test evidence?            [blocks: fix for js.sh:146]  [reversible: yes]
**Why it matters now:** as `test`, it is skipped by `SKIP=test` (review finding 3). As `typecheck` or `extra`, it would
run, but its log would no longer be required test evidence. The web kit runs it and adds its log to TEST_LOGS.
**Context:** design.md's plan lines: SKIP applies by kind, and only `test`, `property` and `e2e` logs count as evidence.
`step_skip_name` is in run.sh. The web kit's behaviour is in its `lib/vlib/js.sh:133-136`.
**Options:**
  A. Add a kind, such as `suite` (no SKIP name, its log required evidence), to `AV_KINDS`, `step_skip_name`, `av_run_plan` and ADAPTER.md.
  B. Plan it as `typecheck` and accept optional evidence. Smaller, but a silent `JS_FAST_CMD` then passes.
  C. Defer: SKIP=test keeps skipping the repo's whole check.
**Recommendation:** A: it keeps R21's parity exactly. Confidence: medium.
  What would change it: the user deciding that SKIP=test should skip a combined command.
  If it turns out wrong: one kind to remove, with no data involved.
**Timeline impact:** none (about 10 lines; fits S2b's T8, js's other verbs).
