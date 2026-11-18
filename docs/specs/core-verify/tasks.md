# core-verify: tasks

Stage S2, three nights. Tests come first inside each task, in new `tests/test-verify-*.sh` files (D-1); mock kits take
additions only. Each test file sources `tests/lib.sh`, builds its scratch repo from a copy of the core and of
`tests/mocks/web` (and `tests/mocks/workspace` where the requirement says both), and fakes tools with stubs in
`$WORK/bin`, never the real package managers or scanners. A test that needs `node` prints `# node isn't on PATH: JS
module cases NOT RUN` and runs the rest. Property cases use a fixed `RANDOM` seed and 50 cases each.

Size: about 2,300 lines with tests (an estimate from the sources' 1,000 lines, plus new tests). That doesn't fit one
night, so the campaign splits it in three (core-workflow D-14: A, D-17: A, then core-verify D-3: A): S2a is T1–T7 and
T11, S2b is T24, T8 and T12–T19, S2c is T9, T10 and T20–T23. T24 (the S2a review's follow-ups) was added on
2026-11-16 (core-workflow D-21: A).

**Each id is its own tests, then its code** (core-verify D-2: A, 2026-11-15). The first version of this file paired a
test-only id with the next id's code ("red until T2"). Hawthorne needs every task's verify and `agent-verify fast` to
pass on the stage branch after it merges, so a red-by-design id would park. The ids, their order and the stages stay;
each former pair's work is split by scope instead. plan.md has each task's files, cases, requirements, verify and dependencies, and
wins where this list is shorter.

Every task's verify is its own test file, then `agent-verify fast` (all tests plus shellcheck) with no new failures.
New keys' rows go in the D-5 fixtures (`tests/fixtures/kit-info-defaults.tsv`, `-full.tsv`).

**A mock value lands with the file it names** (reconcile, 2026-11-14). `kit-info health` FAILs on a `VERIFY_STACKS`,
`FORMATTERS` or `SCAN_RULE_PACKS` entry that doesn't resolve (R20), and `tests/test-contract.sh:80` and `:217` need
health to exit 0 on both mocks. So each such line is added by the task that creates what it names: T1 the scanner
values and rule pack, T5 the workspace demo module, T7 and T8 the js lines, T9 and T10 the py lines.

- [ ] T1: The seven adapter keys and `kit_tool_hint` (D-12), ADAPTER.md, the D-5 fixtures, the web mock's scanner
  values. Verify: `tests/test-verify-keys.sh`.
- [ ] T2: `kit-info` health for the new keys, and the shared module resolution. Needs T1. Verify:
  `tests/test-verify-health.sh`.
- [ ] T3: The driver: flags, root, parsed config (core-verify D-1), the step runner and summary lines. Verify:
  `tests/test-verify-core.sh`.
- [ ] T4: Test evidence, untested accounting, tool hints and the verify stamp through S1's `kit_stamp_write`. Needs T1,
  T3 and S1. Verify: `tests/test-verify-stamp.sh`.
- [ ] T5: The module protocol (resolve, call, plan check and run) and the workspace mock's demo module. Needs T2, T4.
  Verify: `tests/test-verify-stacks.sh`.
- [ ] T6: The graph slot and coverage: `VERIFY_GRAPHS`, the prefix graph, `--all`, untested counts. Needs T5. Verify:
  `tests/test-verify-graph.sh`.
- [ ] T7: The js module for fast and full, `ws-graph.mjs` moved as-is, `VERIFY_STACKS=js` on the web mock. Needs T6.
  Verify: `tests/test-verify-js.sh`.
- [ ] T8: The js module's e2e, deps-diff, rules, paths, tools and format verbs, `FORMATTERS=js`. Needs T7. Verify:
  `tests/test-verify-js-verbs.sh`.
- [ ] T9: The py module for fast and full, `VERIFY_STACKS=py`. Needs T6, T8. Verify: `tests/test-verify-py.sh`.
- [ ] T10: The py module's rules, scan, paths, tools and format verbs, `FORMATTERS=py`. Needs T9. Verify:
  `tests/test-verify-py-verbs.sh`.
- [ ] T11: The stamp against S1's Stop gate on both mocks and in a linked worktree (S2a's exit criterion). Needs T4, T6
  and S1. Verify: `tests/test-verify-gate.sh`.
- [ ] T12: The formatter hook `hooks/kit-format-and-lint.sh`, its `hooks/kit-hooks.json` entry, and health wording per
  hook. Needs T2. Verify: `tests/test-verify-format.sh`.
- [ ] T13: The formatter hook on the workspace mock and in worktrees. Needs T12. Verify:
  `tests/test-verify-format-ws.sh`.
- [ ] T14: The code scanner and rule packs, gitleaks, `ENV_FALLBACK_FROM`. Needs T6. Verify:
  `tests/test-verify-scan.sh`.
- [ ] T15: Value scans (redacted) and audit. Needs T14. Verify: `tests/test-verify-audit.sh`.
- [ ] T16: The change report (`diff`) and the attention seam. Needs T6. Verify: `tests/test-verify-diff.sh`.
- [ ] T17: `paths`. Needs T14. Verify: `tests/test-verify-paths.sh`.
- [ ] T18: `formal`, and `e2e` as the S3 seam. Needs T6. Verify: `tests/test-verify-modes.sh`.
- [ ] T19: The docs: README.md layout, AGENTS.md's `--help` ranges and an agent-verify section. Needs T13, T15–T18.
  Verify: `tests/test-verify-docs.sh`.
- [ ] T20: Workspaces for fast and full: the per-repo loop, one stamp at the root (core-workflow D-8: A). Needs T14.
  Verify: `tests/test-verify-workspace.sh`.
- [ ] T21: Workspaces for diff, audit, paths, formal and e2e. Needs T15–T18, T20. Verify:
  `tests/test-verify-workspace-modes.sh`.
- [ ] T22: The S2 exit check, end to end on the web mock, with the D-18 grep. Needs T8, T10, T11, T19, T21. Verify:
  `tests/test-verify-exit.sh`.
- [ ] T23: A read-through for kit-specific words; fixes go to the file's owner task. Needs T22. Verify:
  `tests/test-clean.sh`.
- [ ] T24: The S2a review's follow-ups: a module covers its targets only after its plan runs a step (core-verify
  D-4: A), and a `suite` plan-line kind that SKIP doesn't skip and that counts as test evidence, used for js's
  `JS_FAST_CMD` (D-6: A, review finding 3). Needs T7; T8 needs it. Runs first in S2b. Verify:
  `tests/test-verify-followups.sh`.
- [ ] T25: The S2e wrap-up review's follow-ups (core-verify D-9: A, D-10: C, D-11: A, D-12: A; added at the 2026-11-17
  check-in, core-workflow D-25: A): py's `detect` applies to unmanaged Python, VENDORED_PATHS matches the raw or the
  repo-relative path, RISK_PATHS labels win, R2 names only the PASS and FAIL lines, and Codex's two py.sh P2s. Needs
  T22. Runs in S2f. Verify: `tests/test-verify-review-s2f.sh`.
- [ ] T26: A summary warning when VENDORED_PATHS covers a whole workspace repo, so semgrep and gitleaks skip it
  (core-verify D-14: A), and the last re-review of S2f's fixes (2c252a3), capped by core-workflow D-26: A. Added at the
  2026-11-18 check-in. Needs T25. Runs in S2g. Verify: `tests/test-verify-vendored-warn.sh`.

**Three stages (core-workflow D-17: A, re-cut by core-verify D-3: A, 2026-11-15).** S2a is T1–T7 and T11: the keys,
the driver, the stamp against S1's gate, the module protocol, the graph slot and js. S2b is T24, T8 and T12–T19: the S2a
review's follow-ups, js's other verbs, the formatter hook, scanners, audit, diff, paths, formal, e2e and the docs. S2c is T9, T10 and T20–T23: py,
workspaces, the end-to-end exit check and the read-through. campaign.md gives each stage its exit criteria.
