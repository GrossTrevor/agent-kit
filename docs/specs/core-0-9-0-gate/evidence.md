READY — NEEDS ATTENTION: the change report's risk paths are the Stop hook (R12) and comment-only edits in `policy.sh` and `kit-enable.sh`; the review needed four rounds (r1 to r3 fix-needed, r4 approve); 9 backlog entries wait to be filed after S6's merge; 17 "untested: file" lines (the core has no stack module; `tests/run.sh` ran every new test file, 406 of 406 pass)

# Evidence: core-0-9-0-gate (campaign core-0-9-0, stage S7)

Branch `ship/core-0-9-0-s7-core-0-9-0-gate`, reviewed and verified at 216ee03, plus a docs-only commit with this file and one
release-notes edit. Base: `main` at e92a9b5 (the merge-base). Spec: `docs/specs/core-0-9-0-gate/requirements.md` (R1 to R17),
`design.md`, `plan.md` (T1 to T4), `decisions.md` (D-1 A, D-2 A, D-3 A, decided at the 2026-12-22 check-in; none open, none
decided by the run). Hawthorne run 20261222T185553Z.

`kit-status core-0-9-0-gate --line`, read before this evidence was recorded:

```
core-0-9-0-gate: tasks in progress · 3/4 tasks · M1 2026-12-22 no estimate · next: agent — finish T4
```

## Needs attention

From `agent-verify diff` on 216ee03 ("Change report: RISK", 18 changed files, 20 needing attention):
- **guard: `hooks/kit-require-verify.sh`.** One line: the "Changed (first 5)" names go through `kc_print_path` (R12). The
  hook's decision still reads the exact list.
- **policy: `lib/hawthorne/policy.sh`; release: `tools/kit-enable.sh`.** Comments only: what a non-zero `kc_repos` status
  means now (D-1 A).
- **17 `untested: file` lines.** The core has no stack module, so `agent-verify` can't attribute a test to a shell file.
  `tests/run.sh`, a step of the same run, ran every new test file (counts below).
- No migration, dependency change, adapter key or deleted test.

Other items for the user:
1. **Behaviour changes** (release-notes.md, MIGRATION text): a workspace with no repo has no fingerprint, so verify FAILs
   there; a failed repo list now stops the gate and verify; a tab in a file name shows as `\x09` in the change report.
2. **The review went past the spec's file list.** Its confirmed findings were in `lib/verify/workspace.sh`,
   `lib/verify/evidence.sh` and `kit_changed_source`, which design.md said "stays as it is". Each fix only tightens, which the
   campaign's delegation lets the run decide.
3. **T1 and T2 were recorded late.** The user's locked edit (bb8318f, D-3 A) kept
   `tests/test-verify-diff-paths-0-8-2.sh` red until T3, as plan.md says, so `fast` FAILed after T1's and T2's merges on that
   file's two assertions alone (399 of 400 and 400 of 401 files passed). `hawthorne task … done` takes only a passing line.
   T1, T2 and T3 were recorded together, with the first `fast` that passed on the head holding all three.
4. **Backlog.** Nothing was filed: S6's unmerged branch already holds B-238 to B-242, so an id taken here would be used
   twice. The entries are under Known limits in release-notes.md, for the check-in to file once S6 is merged.
5. **A refused command.** In fix round r1 the run's guard refused one heredoc that only edited a test file. Nothing ran, and
   the edit was made with the Edit tool. In review r2 it refused one repro script for its byte escapes; fix round r2's test
   covers that case. No task was parked.

## Verification

- `agent-verify full` on 216ee03: `VERIFY full: PASS (7 steps; untested: 17 files)`. `tests/run.sh`: 406 of 406,
  `ok - shellcheck (494 files)`. `full` also passed on 43f5732, 41af256 and b899787, the heads that r1, r2 and r3 reviewed.
- `agent-verify fast` after T3's merge: `VERIFY fast: PASS (2 steps; untested: 12 files)`, 402 of 402.
- New test files, with their counts in the final `full`:
  - `tests/test-fingerprint-repos-0-9-0.sh` (T1): 589
  - `tests/test-changed-exclude-0-9-0.sh` (T2): 893
  - `tests/test-path-print-0-9-0.sh` (T3): 632
  - `tests/test-gate-review-r1-0-9-0.sh`: 143
  - `tests/test-gate-review-r1b-0-9-0.sh`: 61
  - `tests/test-gate-review-r2-0-9-0.sh`: 73
  - `tests/test-gate-review-r3-0-9-0.sh`: 73

  Each was red on the code before its change and green after it: 403, 140, 186, 58, 22 and 22 failing assertions for all but
  r2's, whose agent reported the red cases without a count.
- The six entries: B-159, B-162 and B-163 are reproduced and closed in T1's file, B-161 and B-145 in T2's, B-146 in T3's.
- For ordinary names the fingerprint equals 0.8.3's on both mock kits: T1's R6 property compares 108 generated trees with
  0.8.3's functions put back, in C and UTF-8. T2's R9 does the same for the change list (1274 comparisons).
- `git diff --name-only main HEAD -- tests/ agents skills`: the seven new files and the user's locked edit, nothing else.
- No e2e: no user journey changes (plan.md, Needs attention 7).
- Not run: any bash older than 5.3 (none is installed).

## Review

`.agent/review/ship/core-0-9-0-s7-core-0-9-0-gate.md`, round r4: **approve**. Codex ran in every round.
- r1, on 43f5732, fix-needed: nine findings, all fixed with tests. The two high ones were on main already: with
  `SHELLOPTS=noglob` the gate passed a workspace's unverified changes (F1), and a repo's directory name could run a command
  through `sed` in `agent-verify diff` (F2).
- r1b, the lead's finding before r2: a loop over a list whose temp file bash can't create ran zero times, so the gate passed.
- r2, on 41af256, fix-needed: G1 (verify could check a clean repo in place of a changed one with an odd name, and stamp), G2
  (a slip in the r1 fix: repos after one that can't be entered were lost), G3 (a check no test covered). All closed.
- r3, on b899787, fix-needed: H1, a regression against main from the r1 fixes (a repo whose name ends in a newline passed the
  gate). Closed.
- r4, on 216ee03, approve: 128 comparisons with main over odd repo names found nothing that main refuses and this branch
  passes.
