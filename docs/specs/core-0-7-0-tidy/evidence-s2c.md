NOT READY: four open [confirmed] findings in review-s2c.md wait on the user (finding 2, medium, review D-6; finding 8, low, review D-7; two lows from the fix-round re-review). Verify passes on HEAD.

# core-0-7-0-tidy: evidence, stage S2c

`kit-status core-0-7-0-tidy --line` (before this bundle was linked):
`core-0-7-0-tidy: tasks in progress · 6/6 tasks · M1 2026-12-08 no estimate · next: agent — /overstreet core-0-7-0-tidy (integrate, then review)`

Branch `ship/core-0-7-0-s2c-core-0-7-0-tidy` at `0c5995c`, against `main` (merge-base `d02f932`). Built by the
verifier in the main checkout during Hawthorne stage S2c of campaign core-0-7-0, 2026-12-08.

## Needs attention (from `agent-verify diff`, `.agent/change-report.md`)

`CHANGE REPORT: RISK  (17 files, 10 needing attention)`

- **rules**: `rules/CORE-RULES.md`. Expected: R16 (D-2 A) adds the `## Background work` section, 8 lines with its
  heading. Every agent loads this file, so it is the one change every kit's agents see.
- untested: file `bin/kit-info`, `lib/tidy.sh`, and the seven new `tests/*.sh` files (9 files). **This is not a missing
  test.** It means no stack module (js, py) checks this repo, so agent-verify can't map a test to a shell file. The
  shell tests run through `tests/run.sh` in the `extra: tests/run.sh` step, and every new test file ran and passed
  there (counts below).
- No dependency change, no migration, no auth path, no deleted test. No guard, hook, installer, `lib/hawthorne/`,
  `agents/`, `skills/`, `templates/`, `lib/adapter.sh`, mock or render-sum file changed (R19; `git diff --stat
  d02f932..HEAD` lists only the 17 files in the report).

## Open findings (why NOT READY)

From `docs/specs/core-0-7-0-tidy/review-s2c.md` (first review: 8 confirmed; fix round `66b94a5` + `24b19af` fixed
1, 3, 4, 5, 6, 7; re-review: 2 new lows). The review file's own first line is `fix-needed`, and its finding lines are
not re-tagged, so it still shows ten `- [confirmed]` lines; per the re-review these four are open:

1. **Finding 2, medium, review D-6** (brief `docs/proposals/core-0-7-0-tidy-review-s2c-head.md`): a detached worktree
   listed `clean up` that gets a commit before the user runs the script is still removed; the commit ends up on no ref.
   Worktrees on a branch are safe (`del_branch` stops). Options A and B need a locked test edit, so a run can't land
   them. Recommendation in the brief: A (`rm_worktree <repo> <path> <sha>`), confidence medium.
2. **Finding 8, low, review D-7** (brief `docs/proposals/core-0-7-0-tidy-review-s2c-ignored.md`): ignored files (such
   as `.agent/` notes) in a removed worktree are deleted with it, unannounced in the listing. Recommendation: B (keep
   the behaviour, known-limit line), confidence low.
3. **Re-review low, `lib/tidy.sh:317`**: `timeout -k 2` bounds one process, not a process tree, under uutils
   `timeout` (`/usr/bin/timeout` here, uutils 0.10.0). A `claude` whose child ignores TERM keeps the listing waiting
   past R7's 20 s (repro `rr-1-timeout-process-tree.sh`: 8 to 9 s with a 1 s bound; 3 s under GNU timeout).
   release-notes.md:27 ("killed 2 s later") overstates it on this machine.
4. **Re-review low, `lib/tidy.sh:130` with `:196`**: an unreadable index makes `tidy_submodules` answer "has one", so
   the worktree lists `kept: status unreadable, submodules` even with no submodule. Keeping it is correct
   (fail-closed); the `submodules` reason is false (repro `rr-2-unreadable-says-submodules.sh`).

D-6 and D-7 are **not filed yet**: `kit-status decision list core-0-7-0-tidy --open` prints `no decisions here` (D-1
to D-5 are all decided). Their ids are labels until the lead files them, HEAD brief first. release-notes.md's Known
limits states both as open questions with today's behaviour standing.

Repros for all of these: `.agent/review/ship/core-0-7-0-s2c-core-0-7-0-tidy/` (each `bash <path>`, scratch under
`$TMPDIR`).

## Spec, tasks, packages

- Spec: `docs/specs/core-0-7-0-tidy/requirements.md` (R1 to R20), `design.md`, `plan.md`, `tasks.md`,
  `decisions.md` (D-1 to D-5 decided), `release-notes.md`, `review-s2c.md`.
- Tasks covered (kit-status: 6/6 done): T2 (listing, with tests T1), T4 (sessions, T3), T6 (script and read-only, T5),
  T8 (health line, T7), T10 (CORE-RULES section, T9; landed on the stacked S2 branch), T11 (release notes and full).
- Affected: `bin/kit-info`, new `lib/tidy.sh`, `rules/CORE-RULES.md`, `AGENTS.md` (kit-info help range `3,37`, one
  line on `kit-info tidy`), 7 new test files. One package (the core); no adapter key.

## Requirements against what shipped

| R | What | Shipped | Evidence |
|---|---|---|---|
| R1 | listing of worktrees and branches per repo | yes | `test-kit-info-tidy.sh` (321), both mocks |
| R2 | holders, D-4 A | yes; squash merges read `unmerged` (known limit) | same; review repro 7 |
| R3 | ages, `--days` 0..3650, exit 2 before reading | yes | same |
| R4 | verdicts | yes, plus `status unreadable` and `submodules` (fix round, fail-closed) | same; `test-kit-info-tidy-review-fixes.sh` (57) |
| R5 | summary line | yes | `test-kit-info-tidy.sh` |
| R6 | exit codes 0/1/2 | yes | same |
| R7 | sessions via `claude agents --json`, 20 s bound, never `~/.claude/` | yes, **bound partial** (open low 3) | `test-kit-info-tidy-sessions.sh` (178), review-fixes |
| R8 | action script shape, order, `printf %q`, no `--force` | yes | `test-kit-info-tidy-script.sh` (854) |
| R9 | `del_branch` stops on a moved branch | yes for branches; **a moved detached HEAD isn't checked** (D-6) | same |
| R10 | sessions only as `#` comments; nothing-to-clean form | yes | same |
| R11 | property: script names only allowed entries | yes, ≥ 200 entries over ≥ 20 repos | same |
| R12 | property: running the script removes exactly `clean up` | yes; **ignored files go with a removed worktree** (D-7) | same |
| R13 | property: read-only, `--no-optional-locks` | yes; a split index's `sharedindex.*` mtime is freshened by git on any read (re-review, dropped) | `test-kit-info-tidy-readonly.sh` (339) |
| R14 | workspaces | yes | both mocks (`web`, `workspace`) in each file |
| R15 | health `WARN tidy`, never FAIL, never calls claude | yes | `test-kit-info-tidy-health.sh` (41) |
| R16 | `## Background work` with its clauses, ≤ 10 lines | yes (8 lines; four clauses added in the fix round) | `test-core-rules-background.sh` (42), review-fixes, review repro 8 |
| R17 | `--help` lists `tidy`; AGENTS.md range | yes (`3,37`) | locked `test-kit-info-notify-test.sh`, `test-kit-info-tidy.sh` |
| R18 | locked tests pass unchanged | yes: 288 of 288 test files pass | full log |
| R19 | no guard, hook, installer, pinned source, mock line or locked test changed | yes | `git diff --stat d02f932..HEAD` |
| R20 | release-notes.md | yes; overstates the kill bound (open low 3) | `docs/specs/core-0-7-0-tidy/release-notes.md` |

## Verify

- `agent-verify full`, re-run on HEAD `0c5995c` by this verifier (the fix-round merge had already passed;
  only a docs commit came after):
  `VERIFY full: PASS (7 steps; untested: 9 files)`
  - steps: `extra: tests/run.sh` ok (1443 s), test evidence ok, rule packs ok, semgrep new findings ok, gitleaks works
    ok, secret scan of branch commits ok, risky values in added lines ok.
  - `tests/run.sh`: `# tests 288`, `# pass 288`, `# fail 0`; `ok - shellcheck (371 files)` (shellcheck ran; no NOT RUN
    line).
  - warning: `no stack module checks this repo: nothing was typechecked, linted or tested`. Same cause as the
    "untested: 9 files": the core is shell, and its tests run only through `tests/run.sh`, which passed.
- `agent-verify diff`: `CHANGE REPORT: RISK  (17 files, 10 needing attention)`, `VERIFY diff: report written`.
- `agent-verify e2e`: not run. `kit-info slots e2e` reports `e2e: filled playwright (kit)` (`npx playwright test`),
  the kit's default, not a repo choice. This change is a CLI command and a rules section: no user journey, API route or
  database (plan.md, Needs attention 8). Every new test drives `$CORE/bin/kit-info` end to end on scratch repos.
- `agent-verify formal`: not applicable (no `formal/` directory).
- Mutation score: not available (no mutation tool configured).
- Logs: `.agent/logs/full-01-extra-tests-run-sh.log`.

### New test files and counts (from the full log)

| file | task | cases |
|---|---|---|
| `tests/test-kit-info-tidy.sh` | T2 (D-5 A locked edit by the user) | 321 |
| `tests/test-kit-info-tidy-sessions.sh` | T4 | 178 |
| `tests/test-kit-info-tidy-script.sh` | T6 | 854 |
| `tests/test-kit-info-tidy-readonly.sh` | T6 | 339 |
| `tests/test-kit-info-tidy-health.sh` | T8 | 41 |
| `tests/test-core-rules-background.sh` | T10 | 42 |
| `tests/test-kit-info-tidy-review-fixes.sh` | S2c fix round | 57 |

1832 cases in 7 new files; no existing test file changed.

## Reviewer verdict

`review-s2c.md`: first review `fix-needed` (8 confirmed); fix round re-review **`fix-needed`** for the two lows above,
with D-6 and D-7 still the user's. Codex second opinion ran in both rounds; its unconfirmed points are under "Dropped"
with reasons.

## What the user must do (commands for the lead to turn into steps)

No migrations, deploys, env vars or adapter keys. In order:

1. File the D-6 brief first, so its id matches the review's label (in the main checkout, on the ship branch):
   `kit-status decision add core-0-7-0-tidy --file /home/trevorgross/kits/agent-kit-core/docs/proposals/core-0-7-0-tidy-review-s2c-head.md --by reviewer`
2. File the D-7 brief:
   `kit-status decision add core-0-7-0-tidy --file /home/trevorgross/kits/agent-kit-core/docs/proposals/core-0-7-0-tidy-review-s2c-ignored.md --by reviewer`
3. Answer them (Claude Code input): `/decide core-0-7-0-tidy`
4. Decide the two re-review lows (brief below). Any fix goes in a new test file (every file here is locked) and gets
   `agent-verify full` again.
5. (optional: before the PR) drop `docs/proposals/T2-impl.md`, D-5's brief, already filed in decisions.md:
   `git rm /home/trevorgross/kits/agent-kit-core/docs/proposals/T2-impl.md`
6. Merge at the check-in as the campaign does (`/moab checkin core-0-7-0`), or push for a PR:
   `git push -u origin ship/core-0-7-0-s2c-core-0-7-0-tidy`
7. After the merge: `kit-status mark core-0-7-0-tidy merged`, then `kit-status mark core-0-7-0-tidy milestone M2`.
8. (optional: after merging, to try it) `kit-info tidy` in the main checkout, then `kit-info tidy --script`; read the
   script before running it yourself.

### D-n (proposed, not filed): Fix the two re-review lows in `lib/tidy.sh` before S2c merges?   [blocks: S2c merge]  [reversible: yes]
**Why it matters now:** both are known and unfixed; merging as is ships a 20 s bound that can be outlasted and a false `submodules` reason.
**Context:**
- Low 3: `lib/tidy.sh:317`; uutils `timeout` kills the child only (review-s2c.md, re-review, `rr-1`). release-notes.md:27 claims a kill after 2 s.
- Low 4: `lib/tidy.sh:130`, `:196`; the worktree is still kept, only the reason is wrong (`rr-2`).
- Neither changes what the script deletes (re-review, "Loosening").
**Options:**
  A. Fix both in a short task (read the CLI output with `read -t` and an exit sentinel; `tidy_submodules` returns 2 when unsure), new test file, one more re-review.
  B. Fix neither; correct release-notes.md:27 and add both as known limits.
  (C. defer — B's notes only, as tonight's default.)
**Recommendation:** B because neither can lose data, and A touches the deletion logic's inputs. Confidence: medium.
  What would change it: sessions listing hanging in practice.
  If it turns out wrong: a slow `kit-info tidy`, seen at once; A is about an hour.
**Timeline impact:** A: about 1 h plus a re-review; B, C: none.

## What could go wrong after merge

The new command reads only (R13's property test on 40+ repos), so the listing itself can't damage a repo; the risk is
the script the user runs. A detached worktree that got a commit after the listing is removed and the commit goes
unreferenced (D-6): it is still in the object store until `git gc` expires it, so `git fsck --lost-found` (or the
worktree's reflog before removal) recovers it, and a user who re-lists right before running the script avoids it.
Ignored notes in a removed worktree are lost for good (D-7); they'd be noticed as a missing review or evidence file.
A moved branch stops the script at `del_branch`, so a branch can't be lost silently. A slow or hung `claude agents`
(low 3) shows as `kit-info tidy` not returning; `--no-sessions` works around it. Health only ever adds a WARN line, so
moab preflight and `kit-info health` can't start failing. Rolling back is a revert of the merge: nothing persists
(no adapter key, no state, no installed file beyond the rules section, which the next kit sync carries).

## Open decisions

`kit-status decision list core-0-7-0-tidy --open`: none filed. Pending filing: review D-6 and D-7 (steps 1 and 2),
then `/decide core-0-7-0-tidy`; and the proposed brief above for the two lows.
