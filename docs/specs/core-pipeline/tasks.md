# core-pipeline: tasks

Stage S3, shared with capability-slots. Tests first. Each task stays at about 200 changed lines, names the files it
owns, and has a verify command. Cross-spec order for S3 (reconcile, 2026-11-14): capability-slots T1–T3 (`E2E_FRAMEWORK` and `kit-info slots`),
then T1–T7 here, then capability-slots T4–T8 (its T8 after T4 and T6 here). `CLIENT_EXPOSED_PREFIXES` comes from
core-verify (S2). Otherwise the templates name keys that aren't registered, and they can't render. Both specs edit
`lib/adapter.sh`, `ADAPTER.md`, `bin/kit-info`, `README.md`, the web mock and the D-5 fixtures, one task at a time.

**Each id is its own tests, then its code** (core-pipeline D-1: A, 2026-11-18, as core-verify D-2: A). T1 and T3 below
were test-only and would stay red until a later id, and Hawthorne needs `agent-verify fast` to pass after every task.
So each id now writes one new test file and the code it tests, as plan.md's Task index lists: T1 the five keys and the
`kit-status` default; T2 the derived render values; T3 WORKFLOW-RULES; T4 the agents; T5 the spec, verify and
formal-model skills; T6 ship and onboard; T7 the cross-template test (`tests/test-pipeline.sh`) and README.
`PIPELINE_ONLY` is dropped. plan.md is the source for each id's owned files and verify. All seven run in S3a
(core-workflow D-27: A).

- [ ] T1: Tests for the new keys and the derived values. Owns `tests/test-pipeline-keys.sh` (new). It covers R23,
  R27 (defaults, mock values), R28 and R29, per design.md "Tests". Verify: `bash tests/test-pipeline-keys.sh` runs and
  fails only on the keys and values T2 adds, not on a setup error.
- [ ] T2: The new keys and the derived render values. Owns `lib/adapter.sh` (rows for `TEST_STACK_HINTS`,
  `WORKTREE_DEPS_NOTE`, `REVIEW_CHECKS`, `ONBOARD_STEPS_FILE`, `TOOLS_CHECK_CMD` (empty), and the `SKILL_STATUS` default → `kit-status`,
  D-4, with its one changed fixture line), `bin/kit-info` (`render_value` and the name check accept `REVIEW_PATH`,
  `EVIDENCE_PATH`, `DENY_COMMANDS_FILE` and `ALLOW_COMMANDS_FILE`; the `--help` header is unchanged), ADAPTER.md (the rows; "Skills and rules" gains `agents/`,
  `rules/WORKFLOW-RULES.md`, the derived values, and "the rendered `name:` is the installed name"), and additions to
  `tests/mocks/web/kit/adapter.conf`, plus a line per new key, with its default, in both
  `tests/fixtures/kit-info-defaults.tsv` and `tests/fixtures/kit-info-full.tsv` (D-5), in `lib/adapter.sh` order. Verify: `bash tests/test-pipeline-keys.sh && tests/run.sh`.
- [ ] T3: Tests for the templates. Owns `tests/test-pipeline.sh` (new) and the mock web kit's onboarding-steps file
  (new, synthetic). It covers R4–R26 per design.md "Tests", including the key table both ways and `PIPELINE_ONLY`.
  Depends on T2 and on the cross-spec keys above. Verify: `bash tests/test-pipeline.sh` runs and fails because the
  templates don't exist yet.
- [ ] T4: The five agent templates. Owns `agents/planner.md`, `agents/test-writer.md`, `agents/implementer.md`,
  `agents/reviewer.md`, `agents/verifier.md` (about 170 lines), per design.md "What each template changes". Verify:
  `PIPELINE_ONLY=agents/ bash tests/test-pipeline.sh`.
- [ ] T5: The spec, verify and formal-model skills. Owns `skills/spec/SKILL.md`, `skills/verify/SKILL.md`,
  `skills/formal-model/SKILL.md` (about 130 lines). Verify:
  `PIPELINE_ONLY=skills/spec bash tests/test-pipeline.sh && PIPELINE_ONLY=skills/verify bash tests/test-pipeline.sh && PIPELINE_ONLY=skills/formal-model bash tests/test-pipeline.sh`.
- [ ] T6: The ship and onboard skills. Owns `skills/ship/SKILL.md`, `skills/onboard/SKILL.md` (about 170 lines), with
  onboarding's generic half only (design.md "Onboarding: what stays in the web kit"). Verify:
  `PIPELINE_ONLY=skills/ship bash tests/test-pipeline.sh && PIPELINE_ONLY=skills/onboard bash tests/test-pipeline.sh`.
- [ ] T7: The workflow rules and the README. Owns `rules/WORKFLOW-RULES.md` (about 45 lines) and README.md (the
  layout block and "What it holds" gain `agents/`, the five skills and WORKFLOW-RULES). Verify:
  `PIPELINE_ONLY=rules/ bash tests/test-pipeline.sh && tests/run.sh`. The last run also covers T4–T6 together, the
  D-18 grep and `tests/test-clean.sh`.

T4–T7 own disjoint files and can run in any order after T3. Stage exit criteria this spec makes checkable: "the agent
and skill templates render for both mock kits with no unknown `{{KEY}}`" is T3's R4 case, and "the D-18 grep prints
nothing" is T3's R7 case (it also covers `agents/`, which the campaign's grep omits).
