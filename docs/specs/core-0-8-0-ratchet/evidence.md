# Evidence: core-0-8-0-ratchet (campaign core-0-8-0, stage S3)

Branch `ship/core-0-8-0-s3-core-0-8-0-ratchet`, base `100325750d721bf64f95393c97cefc34511abeee` (main, which already
holds S1: PR #37). Written by the Hawthorne lead from the verifier's checks: the verifier's own `agent-verify full` was
cut off by its handback, so the lead reran `full` and `diff` and assembled this file. No verdict is claimed beyond what
the lines below show.

## Verify

- `VERIFY full: PASS (7 steps; untested: 11 files)`. `tests/run.sh` ran 326 test files, 0 failed, including the four
  new ones: `test-verify-ratchet-0-8-0.sh` (323), `test-verify-ratchet-counts-0-8-0.sh` (208),
  `test-verify-ratchet-mode-0-8-0.sh` (103), `test-verify-ratchet-review-r1-0-8-0.sh` (34). semgrep, gitleaks, the
  branch secret scan and risky added values: ok.
- `VERIFY fast: PASS (2 steps; untested: 11 files)` after the fix round; each task's verify line and `fast` passed before
  it was marked done.
- `agent-verify diff`: `CHANGE REPORT: RISK (14 files, 12 needing attention)`.
- e2e: not applicable (plan.md Needs attention 14: a command-line tool, no UI journey and no HTTP endpoint).

## Needs attention

1. **review.md line 1 still reads `fix-needed`.** The six r1 findings were fixed in one fix round (`fix(review-r1)`,
   3c3f764 and 6c4b0d0) with a case each in `tests/test-verify-ratchet-review-r1-0-8-0.sh`, but the fix round itself was
   not re-reviewed. AGENTS.md requires that only for guard, hook or installer changes, and this round touched none
   (`lib/stacks/js.sh`, `lib/verify/ratchet.sh`, release notes). `kit-status --check` will read line 1 as not approved.
2. **`ADAPTER.md`** (adapter risk path): the `counts` verb row, the Lint ratchet paragraph, `ratchet` in the `AV_MODE`
   row and the Kit verify modes paragraph, all from R15.
3. **"untested: file" ×11** is the core's usual accounting (no stack module maps `lib/` to tests here); `tests/run.sh`
   is the test step and ran every file above.
4. **The ratchet changes when `fast` and `full` pass** (plan.md T4 risk: high). Its guards: the baseline is read only
   from the merge-base, a malformed baseline means none, and a failed or unreadable `counts` never holds a step.

## Requirements to tests

| req | covered by |
|---|---|
| R1 | counts test: nested-package lint, own tsc (`-` rows), no findings, eslint exit 2, `counts build .`; r1 F5 (root-relative tsc keys) |
| R2 | counts test: nested package, the 14 refused lint bodies, no lint script; r1 F1 (pre/post lint), F2 (`$ ~ { ! #`) |
| R3 | counts test: own tsc, `-p`/`--project` scripts, tsc exit 2 counted, the 9 refused bodies; r1 F1, F2 |
| R4 | counts test: py lint with and without uv (logical and physical roots), py typecheck exit 3 |
| R5 | ratchet test: working-tree and branch raises ignored, branch lower ignored, no file, no base branch, no rows, malformed baselines |
| R6 | ratchet test: held lint and typecheck (WARN, both totals, log kept), `-v` held, risen lint and typecheck |
| R7 | ratchet test: counts exit 3, 2, 5, 1, and five bad lines |
| R8 | ratchet test: passing step never counted, test step never held, `[PROPERTY] R8` (200 seeded cases) |
| R9 | mode test: above, none above (no stamp), new, failed call; r1 F4 |
| R10 | mode test: the three `--accept` refusals, accept under a pty, accept after a failed call, missing `cfg/` |
| R11 | mode test: health FAILs `ratchet` as a kit mode; the kit's script never runs |
| R12 | ratchet test: diff and full lines for branch, working-tree and new baselines, unchanged, RISK_PATHS wins; r1 F3 |
| R13 | ratchet test: run against run on both mocks; every locked test in `tests/run.sh` |
| R14 | ratchet test: pkga held, pkgb risen; mode test: workspace rows and accept |
| R15 | counts test: one ADAPTER.md `counts` row, both headers name `counts`; mode test: `--help` is exactly `3,20` and names `ratchet [--accept]`, `ratchet x` exits 2. The ADAPTER.md paragraphs and release notes are checked by reading only |

The release notes' "Test files" equals `git diff --name-only 100325750d721bf64f95393c97cefc34511abeee HEAD -- tests/`
(the four files above), checked after the fix round.

## Review and fix round

Review r1 (Claude + Codex second opinion, `codex review`, ran): fix-needed, six findings, all reproduced, all fixed:
- F1 HIGH: npm `pre`/`post` scripts held a failing step; js `counts` now answers 3 when one exists.
- F2 MEDIUM: `$` expansion in a lint script; js now refuses `$ ~ { ! #` too.
- F3 MEDIUM: the workspace `lint baseline` line vanished when the last glob match wasn't a repo.
- F4 LOW: ratchet mode accepted counts with leading zeros.
- F5 LOW: tsc paths weren't root-relative.
- F6 LOW: release notes wrongly said `audit --accept` has the same refusal.

## Known limits and follow-ups

In release-notes.md's Known limits, and filed in the backlog: the zero-total driver backstop (needs a locked R8 test
edit), signal exits held, ADAPTER.md's `counts` row caveat, `BASE_BRANCH` from the environment (pre-existing),
`--accept` not atomic across repos, and GNU-only `realpath -m` in js (fails safe).

## Morning actions

The Hawthorne morning report writes the steps (push the ship branch, open its PR into main, then
`kit-status mark core-0-8-0-ratchet pr-open`). Before that, review `docs/specs/core-0-8-0-ratchet/review.md` and the
fix round's commits. No S1 merge is needed first: S1 is on main.
