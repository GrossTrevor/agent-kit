READY — NEEDS ATTENTION: untested: file lib/hawthorne/run.sh, tests/test-hawthorne-fold-review-r6.sh, tests/test-hawthorne-fold-review-r7.sh (the repo has no stack module; its tests run through tests/run.sh, which ran and passed); R7-1 (a tracked file named only newlines loses its uncommitted edit) ships as a known limit, not fixed; the round 7 review file still reads `fix-needed`

# core-hawthorne-fold, S6c: evidence (campaign core-0-4-0, verifier)

## Needs attention (agent-verify diff)

`CHANGE REPORT: RISK  (5 files, 3 needing attention)`, compared with `main` (merge-base `40705ee`, S6b's merge):

- untested: file lib/hawthorne/run.sh
- untested: file tests/test-hawthorne-fold-review-r6.sh
- untested: file tests/test-hawthorne-fold-review-r7.sh

These are expected here: no stack module checks this repo, and its tests are `tests/run.sh` (the `EXTRA_FAST_CMD`),
which ran under `agent-verify full` and passed 197 of 197, the two new suites included. No dependency changes, no
deleted tests, no migrations, no auth paths, no RISK_PATHS label hit (nothing under `hooks/`, `policy.sh`, the
adapter, `rules/`, `tools/` or `store.sh`).

Other items:

- **R7-1 is a known limit, not a fix.** A tracked file whose whole name is newlines, with an uncommitted edit, reads as
  a clean tree; the rebase stops and the reset discards that edit. It is already on main, so under D-13 A it is a
  known limit (release-notes.md line added). The reviewer's one-line candidate (`printf '%s\n' "${p//$'\n'/\\n}"` in
  `hw_repo_dirty`) passed every fold suite on a scratch core (review-s6c-r7.md, R7-1). Whether to take it before
  release-0-6-0 is the user's call at the check-in; nothing here needs it.
- **The round 7 review file's first line is still `fix-needed`** with four `[confirmed]` lines. Each has its outcome
  on the branch (table below), but the file wasn't updated, so `kit-status` will show it as "fix-needed, 4 confirmed".
- e2e: not run, and none applies. This stage changes two shell functions, two shell test suites and release notes; no
  UI, HTTP route or database (plan.md Needs attention 1). Each suite drives `$CORE/bin/hawthorne` end to end on
  scratch copies of both mocks.
- Formal: nothing under `formal/` is touched.

## Scope

- Spec: `docs/specs/core-hawthorne-fold/` (requirements.md R4; plan.md T12 and "S6c: the review of T12, and its exit
  criteria"); decisions D-5 A (this spec), core-0-4-0 D-13 A (the fix-round rule) and D-17 A (where S6c runs).
- Tasks covered: T12 (tasks.md T11, tests: `1dcd30a`; T12, code: `7bf20d6`), and round 7's follow-up (`adfb757`:
  R7-2's test, R7-1/R7-3/R7-4's known-limit lines).
- Affected: `lib/hawthorne/run.sh` (`hw_repo_dirty`, `hw_fold_held` only), `tests/test-hawthorne-fold-review-r6.sh`,
  `tests/test-hawthorne-fold-review-r7.sh` (both new, mode 100755), `docs/specs/core-hawthorne-fold/release-notes.md`,
  `docs/proposals/core-hawthorne-fold-review-s6c-r7.md`.

## Verify

- `agent-verify full` (main checkout, branch at `9bf44f9`):
  `VERIFY full: PASS (7 steps; untested: 3 files)  logs: /home/trevorgross/kits/agent-kit-core/.agent/logs`
  - steps: `extra: tests/run.sh` ok 464s; test evidence in test output ok; rule packs exist ok; semgrep, new findings
    ok; gitleaks works ok; secret scan, branch commits ok; risky values in added lines ok.
  - warning: `no stack module checks this repo: nothing was typechecked, linted or tested` (the repo's suite is
    `tests/run.sh`, which ran).
  - `tests/run.sh` (`.agent/logs/full-01-extra-tests-run-sh.log`): `# tests 197`, `# pass 197`, `# fail 0`,
    `ok - shellcheck (278 files)`. Fold suites: test-contract-fold 983, test-hawthorne-fold 288, -report 159,
    -review-r1 121, -r2 44, -r3 92, -r4 216, -r5 174, -r6 214, -r7 52, test-kit-info-fold 159, all ok.
  - A first attempt ran the source repo's `bin/agent-verify` by path instead of the installed `agent-verify`. With no
    kit adapter it skipped `tests/run.sh` and failed at "semgrep, new findings" ("Cannot create auto config when
    metrics are off": no rule packs, so semgrep fell back to auto). That was the wrong binary, not this branch; the
    run above is the one that counts. It may be worth a look separately: an empty pack list gives semgrep's own error,
    not the driver's.
- `agent-verify diff`: `CHANGE REPORT: RISK  (5 files, 3 needing attention)`, `VERIFY diff: report written
  (.agent/change-report.md)`.
- Mutation score: not available (no mutation step in this repo). A hand mutant for the stage's key checks, below.

## S6c's exit criteria (plan.md table)

| # | criterion | evidence | verdict |
|---|---|---|---|
| 1 | T11 and T12 done; `tests/run.sh` passes with shellcheck run, the gated r4 suite included | `kit-status`: T12 done, 6/6 tasks; `test(T12)` `1dcd30a` (tasks.md T11) and `feat(T12)` `7bf20d6`, merged at `f783fda` and `0e81557`. `agent-verify full` PASS; `tests/run.sh` 197/197, shellcheck 278 files ok; `test-hawthorne-fold-review-r4.sh (tests 216)` ok. Its relative-paths gate (r4 line 310, the user's locked edit `b86618b`, on main) only skips when `git worktree add -h` lacks `relative-paths`; this machine's git 2.53.0 lists `--[no-]relative-paths`, so the relative case ran, not skipped (no `skip` line from the r4 suite in the log) | PASS |
| 2 | on both mocks, R6-1's and R6-2's races refused with nothing moved or lost; the fold still folds with every worktree intact | `test-hawthorne-fold-review-r6.sh` 214/214 in the full run. For web and workspace: race (R6-1, RACE_N=4) wants exit 3, ship branch and reflog unchanged, tree clean, refused as held or can't list, hold's `refs/worktree/hold` still at ALPHA; racedirty (R6-2) wants exit 3, branch and reflog unchanged, the uncommitted line still in a.txt, refused as not clean or can't read; intactdel (under the deleter) and intact want exit 0, branch moved, tree identical, no `fixup!` left, recorded as folded. Against main it fails 64 of 214 (round 7's `suite-main.out`), so it catches the old code | PASS |
| 3 | round 7 with Codex; fail-open findings fixed with a test, others known limits; verifier READY or names what's left | `docs/proposals/core-hawthorne-fold-review-s6c-r7.md`: `codex review --base main` and `codex exec` both run (`.agent/tmp/review-s6c-r7/codex-*.out`); 4 confirmed, none fails open against main `40705ee`. Outcomes: table below. R7-2's new suite kills the mutant: on a scratch core from HEAD with both sentinel checks replaced by `:` (round 7's `mutate.py`), `test-hawthorne-fold-review-r7.sh` fails 16 of 52, on both mocks, for both failfind (the fold folds a held range) and failstatus (the edit is lost); on HEAD it passes 52/52 | PASS (verifier READY, with the attention items above) |

## Round 7 findings and outcomes

| id | severity | fails open vs `40705ee` | outcome | checked |
|---|---|---|---|---|
| R7-1 | low | no (main does the same) | known limit, release-notes.md: "A tracked file whose whole name is newlines, with an uncommitted change, reads as a clean tree: the rebase stops, and the reset discards that change." | the line matches the review's wording |
| R7-2 | medium | no (a test gap; HEAD's code is right) | new `tests/test-hawthorne-fold-review-r7.sh` (failfind, failstatus, intact; both mocks) | 52/52 on HEAD; 36/52 on the mutant (16 fail) |
| R7-3 | low | no (doc line) | release-notes.md noglob line reworded (last-entry glob exits 2; otherwise only literal-path repos fold, silently) | matches the review's wording |
| R7-4 | low | no (same class as R6-4) | release-notes.md PATH and environment line now names the dirty check and the lost change | matches the review's wording |

The follow-up (`adfb757`) adds a test and release-notes lines only; it touches no guard, hook or installer code, so
AGENTS.md's "a fix round gets its own review" doesn't call for a round 8.

Reviewer verdict (round 7): request changes, small, nothing in T12's code. Both new reads are sound against signals,
closed or forged stdin, `ulimit`, `TMOUT`, IFS, `SHELLOPTS`/`BASHOPTS`, and names that spell the sentinel.

## What the user does

Nothing beyond the usual check-in: no migrations, deploys, env vars or hosted databases. The lead commits this file;
the merge and the release are the user's, at S6c's check-in.

## After merge

What could go wrong: the two listings now end with a `*-exit=` sentinel read through a process substitution. If a
platform's bash or `find` behaves differently (a `find` that exits non-zero on a vanished entry, a slow listing under
`TMOUT`), the fold refuses where it used to fold: a false refusal, never a fold over a held range or a dirty tree.
It would show as a fold record with outcome `refused` and reason "can't list the refs and worktrees that might hold
the range" or "can't read the tree's state" in the run file and the morning report, with the fixups left in place.
The known limits (R6-4/R7-4 PATH and environment, R7-1 newline names, R7-3 mixed noglob lists) can lose an
uncommitted edit only in those named setups. Rollback: `git revert -m 1` the S6c merge on main restores the temp-file
reads (and R6-1/R6-2 with them); the fold is off unless `RUN_FOLD_FIXUPS=on`, so a kit can also leave it off.

## Open decisions

`kit-status decision list core-hawthorne-fold --open`: none.
