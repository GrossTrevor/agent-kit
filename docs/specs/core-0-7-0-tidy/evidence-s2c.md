READY: D-6 A, D-7 (deferred) and D-8 B were decided at the 2026-12-08 check-in; D-6 A landed with two fix rounds, and the third re-review approves it. Verify passes on HEAD `298c495`.

# core-0-7-0-tidy: evidence, stage S2c

`kit-status core-0-7-0-tidy --line` (before this bundle was linked):
`core-0-7-0-tidy: tasks in progress · 6/6 tasks · M1 2026-12-08 no estimate · next: agent — /overstreet core-0-7-0-tidy (integrate, then review)`

Branch `ship/core-0-7-0-s2c-core-0-7-0-tidy` at `298c495`, against `main` (merge-base `d02f932`). Built by the
verifier in the main checkout during Hawthorne stage S2c of campaign core-0-7-0, 2026-12-08, and brought up to date
by the lead after the check-in's fix rounds.

## Needs attention (from `agent-verify diff`, `.agent/change-report.md`)

`CHANGE REPORT: RISK  (22 files, 12 needing attention)`

- **rules**: `rules/CORE-RULES.md`. Expected: R16 (D-2 A) adds the `## Background work` section, 8 lines with its
  heading. Every agent loads this file, so it is the one change every kit's agents see.
- untested: file `bin/kit-info`, `lib/tidy.sh`, and the nine new `tests/*.sh` files (11 files). **This is not a missing
  test.** It means no stack module (js, py) checks this repo, so agent-verify can't map a test to a shell file. The
  shell tests run through `tests/run.sh` in the `extra: tests/run.sh` step, and every new test file ran and passed
  there (counts below).
- No dependency change, no migration, no auth path, no deleted test. No guard, hook, installer, `lib/hawthorne/`,
  `agents/`, `skills/`, `templates/`, `lib/adapter.sh`, mock or render-sum file changed (R19; `git diff --stat
  d02f932..HEAD` lists only the 22 files in the report).

## Findings, resolved at the 2026-12-08 check-in

The run's review (`review-s2c.md`) left four confirmed findings open. At the check-in the user filed and answered
them (`decisions.md`), and the lead ran the fix round attended (campaign D-10 A):
1. **Finding 2, medium, D-6 A:** the script removes each worktree with `rm_worktree <repo> <path> <sha>`, which stops
   when the worktree's HEAD moved since the listing. The user approved a locked edit to two test files (`78fca73`):
   seven checks in `test-kit-info-tidy-script.sh` and `test-kit-info-tidy-review-fixes.sh` now expect the
   `rm_worktree` line. The fix is `f4e772a`, with the new `tests/test-kit-info-tidy-moved-head.sh`.
2. **Fix round 2's re-review (two lows):** with the worktree's directory gone or unsearchable, `rm_worktree` said
   "already gone", and the prune dropped the moved HEAD git still recorded. `298c495` reads that record and stops,
   with the new `tests/test-kit-info-tidy-gone-head.sh`. The docs no longer claim a commit is "never" lost: a HEAD
   moved away and back again passes the check (a known limit).
3. **Finding 8, low, D-7 (deferred):** ignored files go with a removed worktree; a known limit in release-notes.md.
4. **The two re-review lows, D-8 B:** the uutils `timeout` child-process bound and the false `submodules` reason on
   an unreadable index are known limits; release-notes.md no longer overstates the kill bound.

Fix round 3's re-review: **`approve`**, with one test-only nit left (`tests/test-kit-info-tidy-gone-head.sh:77` misreads
a `TMPDIR` holding a literal backslash-n; `mktemp -d` never makes one). Repros for every round:
`.agent/review/ship/core-0-7-0-s2c-core-0-7-0-tidy/` (each `bash <path>`, scratch under `$TMPDIR`).

## Spec, tasks, packages

- Spec: `docs/specs/core-0-7-0-tidy/requirements.md` (R1 to R20), `design.md`, `plan.md`, `tasks.md`,
  `decisions.md` (D-1 to D-8: D-7 deferred, the rest decided), `release-notes.md`, `review-s2c.md`.
- Tasks covered (kit-status: 6/6 done): T2 (listing, with tests T1), T4 (sessions, T3), T6 (script and read-only, T5),
  T8 (health line, T7), T10 (CORE-RULES section, T9; landed on the stacked S2 branch), T11 (release notes and full).
- Affected: `bin/kit-info`, new `lib/tidy.sh`, `rules/CORE-RULES.md`, `AGENTS.md` (kit-info help range `3,37`, one
  line on `kit-info tidy`), 9 new test files. One package (the core); no adapter key.

## Requirements against what shipped

| R | What | Shipped | Evidence |
|---|---|---|---|
| R1 | listing of worktrees and branches per repo | yes | `test-kit-info-tidy.sh` (321), both mocks |
| R2 | holders, D-4 A | yes; squash merges read `unmerged` (known limit) | same; review repro 7 |
| R3 | ages, `--days` 0..3650, exit 2 before reading | yes | same |
| R4 | verdicts | yes, plus `status unreadable` and `submodules` (fix round, fail-closed) | same; `test-kit-info-tidy-review-fixes.sh` (57) |
| R5 | summary line | yes | `test-kit-info-tidy.sh` |
| R6 | exit codes 0/1/2 | yes | same |
| R7 | sessions via `claude agents --json`, 20 s bound, never `~/.claude/` | yes; the bound holds for the CLI, not its children under uutils `timeout` (D-8 B, known limit) | `test-kit-info-tidy-sessions.sh` (178), review-fixes |
| R8 | action script shape, order, `printf %q`, no `--force` | yes | `test-kit-info-tidy-script.sh` (862) |
| R9 | `del_branch` stops on a moved branch | yes, for branches and (D-6 A) worktrees, a missing directory included | same; `test-kit-info-tidy-moved-head.sh` (66), `test-kit-info-tidy-gone-head.sh` (44) |
| R10 | sessions only as `#` comments; nothing-to-clean form | yes | same |
| R11 | property: script names only allowed entries | yes, ≥ 200 entries over ≥ 20 repos | same |
| R12 | property: running the script removes exactly `clean up` | yes; ignored files go with a removed worktree (D-7 deferred, known limit) | same |
| R13 | property: read-only, `--no-optional-locks` | yes; a split index's `sharedindex.*` mtime is freshened by git on any read (re-review, dropped) | `test-kit-info-tidy-readonly.sh` (339) |
| R14 | workspaces | yes | both mocks (`web`, `workspace`) in each file |
| R15 | health `WARN tidy`, never FAIL, never calls claude | yes | `test-kit-info-tidy-health.sh` (41) |
| R16 | `## Background work` with its clauses, ≤ 10 lines | yes (8 lines; four clauses added in the fix round) | `test-core-rules-background.sh` (42), review-fixes, review repro 8 |
| R17 | `--help` lists `tidy`; AGENTS.md range | yes (`3,37`) | locked `test-kit-info-notify-test.sh`, `test-kit-info-tidy.sh` |
| R18 | locked tests pass unchanged | yes, apart from the D-5 A and D-6 A edits the user made at check-ins: 290 of 290 test files pass | full log |
| R19 | no guard, hook, installer, pinned source, mock line or locked test changed | yes, apart from the user's D-5 A and D-6 A locked edits | `git diff --stat d02f932..HEAD` |
| R20 | release-notes.md | yes; the kill bound and the D-7/D-8 known limits corrected at the check-in | `docs/specs/core-0-7-0-tidy/release-notes.md` |

## Verify

- `agent-verify full` on HEAD `298c495`, in the main checkout at the check-in:
  `VERIFY full: PASS (7 steps; untested: 11 files)`
  - steps: `extra: tests/run.sh` ok (836 s), test evidence ok, rule packs ok, semgrep new findings ok, gitleaks works
    ok, secret scan of branch commits ok, risky values in added lines ok.
  - `tests/run.sh`: `# tests 290`, `# pass 290`, `# fail 0`; `ok - shellcheck (373 files)` (shellcheck ran; no NOT RUN
    line).
  - warning: `no stack module checks this repo: nothing was typechecked, linted or tested`. Same cause as the
    "untested: 11 files": the core is shell, and its tests run only through `tests/run.sh`, which passed.
- `agent-verify diff`: `CHANGE REPORT: RISK  (22 files, 12 needing attention)`, `VERIFY diff: report written`.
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
| `tests/test-kit-info-tidy-script.sh` | T6 (D-6 A locked edit by the user) | 862 |
| `tests/test-kit-info-tidy-readonly.sh` | T6 | 339 |
| `tests/test-kit-info-tidy-health.sh` | T8 | 41 |
| `tests/test-core-rules-background.sh` | T10 | 42 |
| `tests/test-kit-info-tidy-review-fixes.sh` | S2c fix round (D-6 A locked edit by the user) | 57 |
| `tests/test-kit-info-tidy-moved-head.sh` | D-6 A, check-in | 66 |
| `tests/test-kit-info-tidy-gone-head.sh` | D-6 A, fix round 2 | 44 |

1950 cases in 9 new files; no test file from before this spec changed.

## Reviewer verdict

`review-s2c.md`: first review `fix-needed` (8 confirmed); the run's fix round re-review `fix-needed` (D-6, D-7 and two
lows, all decided at the check-in); fix round 2 `fix-needed` (two lows, fixed in `298c495`); fix round 3 **`approve`**
(one test-only nit). Codex second opinion ran in every round; its unconfirmed points are under "Dropped" with reasons.

## What the user must do

No migrations, deploys, env vars or adapter keys. Merge S2's branch (`ship/core-0-7-0-s2-core-0-7-0-tidy`) first,
then this one onto it, then record both at the campaign check-in (`moab checkin core-0-7-0 --record ... --merged`
for a squash or rebase merge). After the merge: `kit-status mark core-0-7-0-tidy merged`. Optional, to try it:
`kit-info tidy` in the main checkout, then `kit-info tidy --script`; read the script before running it yourself.

## What could go wrong after merge

The new command reads only (R13's property test on 40+ repos), so the listing itself can't damage a repo; the risk is
the script the user runs. A worktree whose HEAD moved after the listing stops the script at `rm_worktree` (D-6 A),
even with its directory gone; a HEAD moved away and back again passes, and that commit then goes with the worktree's
reflog (recoverable with `git fsck --lost-found` until `git gc` expires it). Re-listing right before running the
script avoids it.
Ignored notes in a removed worktree are lost for good (D-7); they'd be noticed as a missing review or evidence file.
A moved branch stops the script at `del_branch`, so a branch can't be lost silently. A slow or hung `claude agents`
(D-8 B) shows as `kit-info tidy` not returning; `--no-sessions` works around it. Health only ever adds a WARN line, so
moab preflight and `kit-info health` can't start failing. Rolling back is a revert of the merge: nothing persists
(no adapter key, no state, no installed file beyond the rules section, which the next kit sync carries).

## Open decisions

`kit-status decision list core-0-7-0-tidy --open`: none. D-6 A, D-7 (deferred with its default) and D-8 B were
answered by the user at the 2026-12-08 check-in.
