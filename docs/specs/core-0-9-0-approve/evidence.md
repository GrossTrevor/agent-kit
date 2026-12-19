READY for the user's review and merge: review r3 approves (ce0124b, with Codex) and `agent-verify full` PASS on 83c7673. Needs attention: one decision made by the run (D-6), the risk path `hooks/hawthorne-gate.sh`, a hole in `lib/hawthorne/report.sh` left to S4, and the backlog entries to file at the check-in

# Evidence: core-0-9-0-approve (campaign core-0-9-0, stage S2)

Branch `ship/core-0-9-0-s2-core-0-9-0-approve`, HEAD 83c7673 plus this file, from `main` at c857faa. `kit-status
core-0-9-0-approve --line`: `tasks in progress · 5/5 tasks · M1 2026-12-18 no estimate · next: agent — /overstreet
core-0-9-0-approve (integrate, then review)`, read before the spec was wrapped up.

## Needs attention

1. **D-6, decided by the run (A).** `resume` of a run with no approved copy now needs `--new-overlay` when another run of
   the same repo has a copy. It narrows R9, which is why it was a decision. `decisions.md` says how to reverse it.
2. **A hole left open on purpose: `lib/hawthorne/report.sh:74` and `:311`.** The morning report puts two run-file values
   into bash arithmetic, so a process the lead left running can have a command run outside the sandbox. 0.8.3 has it too.
   requirements.md gives report.sh to S4, so it wasn't changed here. The supervisor's own places are fixed. It should go
   into S4's scope: until then, C-32's promise has this way around it.
3. **Risk path, named by R14:** `hooks/hawthorne-gate.sh`. Its new block runs only when `HAWTHORNE_APPROVED` is set.
4. **The fix rounds needed watching.** r1's fix made the supervisor drop every session's used time, so the time budget
   would never have run out. Every test passed. The lead found it by reading the diff; 3ea0007 fixes it, with a test.
5. **Locked edits, all the user's:** 136283e (`skills/hawthorne/SKILL.md`, its two render sums, `tests/lib.sh`). The night
   only added new test files.
6. **This night didn't run on the new code.** The `hawthorne` on PATH is the installed release, so the approved copy and
   the checkpoints are exercised by the tests only. Their first real night is after 0.9.0 is installed.
7. **An unmerged branch:** `worktree-agent-a4804f21f7645b82c` holds a first try at the `--budget` test whose fixture was
   wrong. The test guard locks a committed test, so the same assertions went into a new file on a fresh branch
   (c23a915), with the fixture corrected. Nothing from the old branch is merged.

"Untested: 17 files" in the verify line means that no stack module covers shell files. `tests/run.sh`, a step of the
same run, runs every test file and shellcheck.

## Verification

| head | what | result |
|---|---|---|
| 83c7673 | `agent-verify full` | `VERIFY full: PASS (7 steps; untested: 17 files)`; tests/run.sh 378 of 378, shellcheck clean on 463 files |
| a3722ec (all five tasks) | `agent-verify full` | `VERIFY full: PASS (7 steps; untested: 14 files)` |
| after T4 | `agent-verify fast`, T4's verify command | PASS; 491, 244, 199 and 44 tests, no failures |
| after T3 | `agent-verify fast`, T3's verify command | PASS; 440, 57, 56, 166, 510, 180 and 244 tests, no failures |
| after T2 | `agent-verify fast`, T2's verify command | PASS; 525, 654, 3694, 64, 23, 56, 297 and 180 tests, no failures |
| after T1 | `agent-verify fast`, T1's verify command | PASS; 601, 184, 297, 166, 56, 66, 159, 44 and 180 tests, no failures |

Only docs changed between ce0124b (the reviewed head) and 83c7673: review-r3.md and two Known limits. Neither fix round
had an `agent-verify` run of its own: each ran its named test files, and the run on 83c7673 covers both. No e2e or formal
model applies (plan.md, Defaults taken).

## Tasks and tests

| task | code | tests (assertions) |
|---|---|---|
| T1 (C-32) | 869745a, 3db187c | e83842f `test-hawthorne-approved-copy.sh` (601); c23a915 `test-hawthorne-resume-budget-record.sh` (92) |
| T2 (C-32) | 70d42c1 | 2d251e6 `test-hawthorne-approved-copy-sessions.sh` (525) |
| T3 (C-39) | 630456d | 39ed354 `test-hawthorne-per-session.sh` (440) |
| T4 (Moab) | 2c94988 | eda004b `test-moab-flags-0-9-0.sh` (491) |
| T5 | a3722ec | docs only, written by the lead |
| r1 fixes | 1fea3a2, 3ea0007 | 0f66860 `test-hawthorne-approve-review-r1-0-9-0.sh` (438); d240750 `test-hawthorne-session-time-0-9-0.sh` (76) |
| r2 fixes | bf0d0fd | df97854 `test-hawthorne-approve-review-r2-0-9-0.sh` (218) |

## Reviews

| round | head | verdict | confirmed | outcome |
|---|---|---|---|---|
| r1 (review.md) | a3722ec | fix-needed | 7: 1 high, 3 medium, 3 low | closed; finding 1's report.sh part is a known limit for S4 |
| r2 (review-r2.md) | 1f60ff6 | fix-needed | 4: 2 medium, 2 low | closed; finding 2's report.sh part is the same known limit |
| r3 (review-r3.md) | ce0124b | approve | none | - |

Codex ran in all three rounds. r3 dropped one finding from each of its two calls, with reasons in review-r3.md.

## Blocked and denied commands

None parked a task. In each case the work went on by a route the rules allow:
- The run guard refused three inline scripts by test-writers (T1, T2, T4), whose text held the user's commands or the CLI's
  name. None ran. T1's test-writer dropped its trial; the other two used the file tools, as CLAUDE.local.md says to.
- The gate denied one `cd <worktree>; git commit` (r1's implementer). The commit was then made on its own.
- The test guard refused an edit to a committed test (item 7 above).

## For the check-in

- **File the backlog.** A run can't yet (B-58 ships with this release). Each is in the release notes' Known limits or the
  reviews:
  - follow-up, **for S4**: report.sh evaluates `.gate_lines_at_start` and `.budget_seconds` as expressions.
  - follow-up: the approved scope isn't recomputed before each session.
  - follow-up: a lead that writes a later `.segment_started` outlasts the time budget.
  - follow-up: the hooks and the supervisor write through symlinks in `.agent/hawthorne/`.
  - follow-up: the supervisor doesn't look for a stop between two sessions.
  - follow-up: `start` trusts the approval in a run file forged under a new id.
  - follow-up: `hw_clean` lets C1 control characters through.
  - follow-up: a stage whose time is used up is told to run a command that refuses, and `moab resume` has no `--budget`.
  - follow-up: Moab's preflight puts `.budget.days` into bash arithmetic (`lib/moab/stage.sh:222`, by reading).
  - follow-up: `hawthorne task ... fail` compares `.attempts` and `.retries` from the run file in bash arithmetic
    (`lib/hawthorne/run.sh`, by reading).
  - follow-up: `hw_refuse_campaign_direct` prints the campaign's name and stage with their control characters (by reading).
  - follow-up: a run stopped before its first session may be reported by `start` as not started (by reading).
  - limit: nothing checks that the user's sandbox write list leaves out `~/.local/state/<KIT_NAME>/`.
  - limit: old approved copies are never removed; `kit-info tidy` could list them.
- **Review D-6** with `/decide core-0-9-0-approve`.
