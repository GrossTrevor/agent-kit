NOT READY: H1 and H3 fail open against main (8d2bc36) and are not fixed (needs attention: the morning check-in decides the brief in `docs/proposals/core-hawthorne-fold-review-s6-r2.md`, fix round 3 or a 0.6.0 known limit)

# core-hawthorne-fold: evidence, stage S6 (campaign core-0-4-0)

- Branch: `ship/core-0-4-0-s6-core-hawthorne-fold`, head **`c3d2c3b00c5e13d84393f4ec2a2ab78366b351b5`** (`git rev-parse HEAD`).
- Reference: main at the run's `base_sha` **`8d2bc362739f94283401691aa6113c3b8cce21f2`** (`060f3d2`, 0.5.0, plus one docs-only commit).
- Spec: `docs/specs/core-hawthorne-fold/` (requirements.md R1-R20, design.md, plan.md, tasks.md, decisions.md D-1 A, D-2 A).
- Tasks covered: T2, T4, T6, T8 (tasks.md T1-T8, folded as plan.md Settled says), plus fix round 1 (`fix-r1`) and fix round 2 (`fix-r2`).
- `kit-status core-hawthorne-fold --line` (before this bundle): `core-hawthorne-fold: tasks in progress · 4/4 tasks · M1 2026-11-29 no estimate · next: agent — /ship core-hawthorne-fold (integrate, then review)`
- Affected packages: the repo's one root (`agent-verify paths`: one root, no `package.json`).

## Needs attention (from `agent-verify diff`, verbatim)

- **adapter**: `ADAPTER.md`
- **adapter**: `lib/adapter.sh`
- **policy**: `lib/hawthorne/policy.sh`

- untested: file bin/hawthorne
- untested: file bin/kit-info
- untested: file lib/adapter.sh
- untested: file lib/hawthorne/overlay.sh
- untested: file lib/hawthorne/policy.sh
- untested: file lib/hawthorne/report.sh
- untested: file lib/hawthorne/run.sh
- untested: file tests/fixtures/hawthorne-overlay-0.5.0.txt
- untested: file tests/fixtures/kit-info-defaults.tsv
- untested: file tests/fixtures/kit-info-full.tsv
- untested: file tests/mocks/web/kit/adapter.conf
- untested: file tests/mocks/workspace/kit/adapter.conf
- untested: file tests/test-contract-fold.sh
- untested: file tests/test-hawthorne-fold-report.sh
- untested: file tests/test-hawthorne-fold-review-r1.sh
- untested: file tests/test-hawthorne-fold-review-r2.sh
- untested: file tests/test-hawthorne-fold.sh
- untested: file tests/test-kit-info-fold.sh

What these mean:
- The three risk paths are each named in plan.md's tasks (T2: `lib/adapter.sh`, ADAPTER.md; T4: `policy.sh`, one new
  `HW_FORBIDDEN` entry). Round 1's guard comparison (54 commands, HEAD against `8d2bc36`) found only rebase spellings
  changing verdict, all toward refused; rounds 2 and 2b found `policy.sh`, `overlay.sh`, `bin/` and `hooks/` unchanged
  since.
- The "untested" lines are agent-verify's stack accounting: no stack module maps this shell repo, so every changed
  source file is counted (as in S5b's evidence). Each of them ran under `tests/run.sh` (`EXTRA_FAST_CMD`), which passed
  192 of 192 files, including the six new fold test files.
- No dependency files changed. No test was deleted or edited: every test file in the diff is new (`A`), and the
  fixture and mock edits are one added line each (`git diff --numstat`: `1 0`).
- Not in the change report, but needing the lead or the user:
  - The brief is **not in the decision log yet**: `kit-status decision list core-hawthorne-fold` lists only D-1 and D-2
    (both decided). The lead files it with `kit-status decision add core-hawthorne-fold --file
    docs/proposals/core-hawthorne-fold-review-s6-r2.md --by reviewer`, as the brief's header says.
  - `.agent/review/ship/core-0-4-0-s6-core-hawthorne-fold.md` is round 1's copy (`fix-needed`, F1-F9 `[confirmed]`).
    All nine are closed by fix round 1 (round 2's recheck); the live reviews are the three in the spec directory.
  - e2e: not run. plan.md Needs attention 1: this spec changes a command-line verb, a run rule and text output, and
    the kit's Playwright slot is for UI and HTTP journeys; each test drives `$CORE/bin/*` end to end on both mocks.
  - Formal: nothing under `formal/` is touched.

## Verify

- `agent-verify full` (once, main checkout, on `c3d2c3b`):
  `VERIFY full: PASS (7 steps; untested: 18 files)  logs: /home/trevorgross/kits/agent-kit-core/.agent/logs`
  - steps: `extra: tests/run.sh` ok 456s; test evidence in test output ok; rule packs exist ok; semgrep, new findings
    ok; gitleaks works ok; secret scan, branch commits ok; risky values in added lines ok.
  - warning: `no stack module checks this repo: nothing was typechecked, linted or tested` (see above: the repo's own
    suite is `tests/run.sh`, which ran).
  - `tests/run.sh`: `# tests 192`, `# pass 192`, `# fail 0`, `ok - shellcheck (273 files)`. The new files:
    `test-contract-fold.sh` 983, `test-hawthorne-fold.sh` 288, `test-hawthorne-fold-report.sh` 159,
    `test-kit-info-fold.sh` 159, `test-hawthorne-fold-review-r1.sh` 121, `test-hawthorne-fold-review-r2.sh` 44 (all ok).
- `agent-verify diff`: `CHANGE REPORT: RISK  (27 files, 21 needing attention)`, then `VERIFY diff: report written
  (.agent/change-report.md)`.
- Mutation score: not available (no mutation step in this repo).
- The six new test files are mode 100755 (`git ls-files -s`).

## S6's exit criteria (plan.md table)

| # | criterion | evidence | verdict |
|---|---|---|---|
| 1 | every task done; `tests/run.sh` passes with shellcheck run | `kit-status`: 4/4 tasks; each id has a `test(Tn)` and a `feat(Tn)` merge (`git log 8d2bc36..HEAD`); `agent-verify full` PASS, `tests/run.sh` 192/192, shellcheck 273 files ok | PASS |
| 2 | on both mocks, folds with a byte-identical tree; refuses the base, a dirty tree, a remote-tracking ref, another local ref, a commit older than the start; a conflict or a tree difference resets to the pre-fold sha; off by default | `test-hawthorne-fold.sh` (288 ok): R7 tree-identical fold (web) and R9 per-repo folds (workspace); refusals for ship-is-base, modified and untracked files, `refs/remotes/origin/x`, another local branch, a tag, `refs/stash`, a linked worktree's HEAD, a fixup of a commit below the start; R8 conflict and R7 added-commit both reset to pre; R2 `off` (both mocks) exit 2, nothing changed; `test-kit-info-fold.sh` the default `off`. Round 1-2 fixes add a worktree's own refs (F2, G4) and refs made mid-fold (F3) | PASS for every case the criterion names. Caveat: H1 and H3 leave one class open, a linked worktree's own `refs/worktree` ref read from the wrong git dir (an edited `.git` file, or `GIT_DIR` set), see criterion 5 |
| 3 | in a run, raw `git rebase` refused; `commit --amend` and `core.hooksPath` still are; both sides in a new contract test file | `test-contract-fold.sh` (983 ok): twelve rebase spellings refused as "rewriting history (use hawthorne fold)" on both mocks, `off` and `on`, each next to an allowed twin; amend, the hook-skipping option, `core.hooksPath`, push, pull keep their 0.5.0 labels; mentions pass; `lint-overlay` and `overlay --add` refuse a rebase rule | PASS |
| 4 | works on git 2.43 (`rebase -i`, no-op sequence editor); before and after shas in the run JSON and the morning report | T6's R6 case: argv `-C <repo> rebase -i --autosquash --no-update-refs <start>`, `GIT_SEQUENCE_EDITOR` and `GIT_EDITOR` both `:`, no forbidden token; R10 record with full before and after shas; T8's `test-hawthorne-fold-report.sh` (159 ok): `## Folds` in the run Markdown, the report's fold line and undo step with short shas | PASS, with two notes: git 2.43 is covered by the argv shape, not by running it (this machine has 2.53; plan.md Settled). H2 (known limit): a halt with the run lock held leaves no fold record, so that one path shows no shas in the run JSON or report |
| 5 | review with the Codex second opinion and one more round; every confirmed finding fixed with a test, or filed as a brief | rounds 1 and 2 and the fix round's own review (`review-s6-r1.md`, `-r2.md`, `-r2b.md`), each with `codex exec` and `codex review --base 8d2bc36…`, run to the end. Outcomes in the table below | MET AS WRITTEN, OUTCOME OPEN: every confirmed finding is fixed with a test, a known limit, or (H1, H3) filed as a brief. The brief itself says it blocks criterion 5 and S6's merge until the check-in decides, and it is not in the decision log yet |

## Review findings and outcomes

| id | severity | fails open vs 8d2bc36 | outcome |
|---|---|---|---|
| F1 | high | yes | fixed (fix-r1 `9fc4a48`), test `tests/test-hawthorne-fold-review-r1.sh` F1; closed in round 2 |
| F2 | high | yes | fixed (fix-r1), test r1 F2 and F2b; closed in round 2 for the named cases (G4, H1, H3 follow on) |
| F3 | medium | yes | fixed (fix-r1), test r1 F3; closed in round 2 |
| F4 | high | yes | fixed (fix-r1), test r1 F4; closed in round 2 for the lock case (G1, G5 follow on) |
| F5 | medium | no | fixed (fix-r1), test r1 F5 and F5b; closed in round 2 |
| F6 | low | no | fixed (fix-r1), test r1 F6; closed in round 2 |
| F7 | low | no | fixed (fix-r1), test r1 F7; closed in round 2 |
| F8 | low, docs | no | fixed (release-notes.md known limit), test r1 F8; closed in round 2 apart from G7 |
| F9 | low | no | fixed (fix-r1), test r1 F9; closed in round 2 |
| G1 | high | yes | fixed (fix-r2 `dc05dd6`), test `tests/test-hawthorne-fold-review-r2.sh` G1; closed in r2b (the unrecorded halt left is H2) |
| G4 | high | yes | fixed (fix-r2), test r2 G4; closed in r2b for the spelling named (the `.git` file removed); the class stays open as H1, H3 |
| G5 | high | yes | fixed (fix-r2), test r2 G5; closed in r2b |
| G3 | low | no | known limit (release-notes.md: nothing else may write the checkout during the fold), test r2 greps it |
| G6 | low | no | known limit (release-notes.md: twelve digits in a ship name or path redacted), test r2 greps it |
| G7 | low, docs | no | known limit (release-notes.md: inline alias, `nice`, `ionice`, `stdbuf`, a leading `! `), test r2 greps it |
| H1 | high | **yes** | **filed** as the brief `docs/proposals/core-hawthorne-fold-review-s6-r2.md`; not fixed (rounds capped, plan "The review" step 5) |
| H3 | high | **yes** | **filed** in the same brief; not fixed |
| H2 | low | no (beyond F1's halt design) | known limit (release-notes.md: a halt with the run lock held isn't recorded) |

Reviewer verdicts: round 1 `fix-needed`, round 2 `fix-needed`, fix round 2's own review `fix-needed` (H1, H3). Dropped
items are listed in each review file with the reason.

What r2b says about fix round 2 loosening anything: nothing. `st_update`'s success path is unchanged and a failed `mv`
now dies loudly as a failed `jq` always did; `hw_fold_held` only adds a refusal; the halt's write moved into a subshell.

## Readiness

**NOT READY (needs attention).** plan.md's Night section: "a fail-open finding left open makes the verifier say NOT
READY, for the check-in to decide." H1 and H3 are open fail-opens against `8d2bc36`: `hawthorne fold` exits 0 and
rewrites a commit that a linked worktree's own `refs/worktree` ref holds, when that worktree's `.git` file points at
another git dir (H1) or the fold runs with `GIT_DIR` set (H3). Both need a deliberate act, and the fold is off by
default (`RUN_FOLD_FIXUPS=off`), so a kit that doesn't opt in is unaffected. Everything else is in: the suite passes, the
scanners are clean, and every other confirmed finding is fixed with a test or recorded as a known limit.

The brief's options: A, fix round 3 (the two-line candidate in `.agent/tmp/review-s6-r2b/candidate-fix.sh`, a new
`tests/test-hawthorne-fold-review-r3.sh`, and its own review; recommended by the reviewer, medium confidence, about 1 h);
B, ship with the known limit worded in review-s6-r2b.md; C, defer (S6 stays unmerged). The decision is the user's,
through `/decide`, once the lead has filed the brief.

## What the user must do

No migrations, deploys or env vars. Once the lead has filed the brief, answer it in Claude Code.

---

**Step 1 — Decide H1 and H3: fix round 3 or a 0.6.0 known limit** (expect: the D-id for the brief, with options A, B and C)
```text
/decide core-hawthorne-fold
```

---

## What could go wrong after merge

If S6 merges as it is (option B), a run with `RUN_FOLD_FIXUPS=on` whose lead folds while a linked worktree's `.git`
file has been edited, or with `GIT_DIR` set, can rewrite a commit that only that worktree's own `refs/worktree`,
`refs/bisect` or `refs/rewritten` ref holds; the tree stays identical (the after-check proves it), so what is lost is
that ref's commit identity, not content. It would be noticed when that worktree's ref no longer is an ancestor of the
ship branch (`git merge-base --is-ancestor`), or in the morning report's fold line. The undo is the report's own step
(`git -C <repo> branch -f <ship> <before>`, while the branch is still at the folded sha), or `git reflog` of the ship
branch; rolling the feature back is a revert of the S6 merge, and every kit that leaves the key at `off` sees only the
new raw-rebase refusal, which only tightens. The other risk is the new `HW_FORBIDDEN` entry refusing a command a run
needs: it refuses raw `git rebase` in command position only, and the contract test pins that a mention passes.

## Open decisions

`kit-status decision list core-hawthorne-fold --open`: none in the log (D-1 and D-2 are decided). The brief for H1 and
H3 is pending filing by the lead; it is then the user's, through `/decide core-hawthorne-fold`.
