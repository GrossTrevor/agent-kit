READY for the user's review and merge: review r4 approves (d411853, with Codex) and `agent-verify full` PASS on ecf1b72. Needs attention: risk paths `hooks/hawthorne-gate.sh`, `lib/adapter.sh` and `ADAPTER.md`; every overlay 0.8.3 wrote must be written and approved again; nine backlog entries to file at the check-in

# Evidence: core-0-9-0-overlay (campaign core-0-9-0, stages S1 and S1b)

Branch `ship/core-0-9-0-s1b-core-0-9-0-overlay`, HEAD ecf1b72 plus this file, merge-base 6b2280d with `main`. It is
stacked on `ship/core-0-9-0-s1-core-0-9-0-overlay` (T1, and T2 merged at the check-in). `kit-status
core-0-9-0-overlay --line`: `tasks in progress · 5/5 tasks · M1 2026-12-18 no estimate · next: agent — /overstreet
core-0-9-0-overlay (integrate, then review)`, read before the spec was wrapped up.

## Needs attention

1. **Risk paths, all named by the spec:** `hooks/hawthorne-gate.sh` (the gate's ask-rule block, which runs only when
   `OVERLAY_ASK_RULES` isn't `allow`), `lib/adapter.sh` (three keys, and `GUARD_HOOK`'s kind), `ADAPTER.md` (their rows).
2. **Overlays from 0.8.3 stop working** until they are written and approved again (R20). MIGRATION.md says so. That
   includes any approved run in a kit that syncs this release.
3. **Locked edits, all the user's:** 40405c9 (three fixtures and `tests/test-kit-hooks-keys.sh`) and 1471448
   (`tests/test-contract-fold.sh`, D-6 A). Night commits add new test files, and five lines to the web mock (D-4 A).
4. **The review took four rounds,** each fix round with its own review and Codex. r1 found three medium fail-open paths.
   r1's fix round opened a new, low one (a fatal bash error in the gate's check read as "no match"), which r2 caught.
5. **Codex disagreed with r4's verdict.** `codex exec` said fix-needed. The reviewer dropped its points with reasons
   (review-r4.md, Dropped): four were already recorded or had no case shown, and one is real but needs an adapter list
   past 64 KB with no temp space.
6. **MIGRATION.md's 0.9.0 section ends "Stage S9 completes this section."** S9 removes that line (release-notes.md).

"Untested: 19 files" in the verify line means that no stack module covers shell files. `tests/run.sh`, a step of the
same run, runs every test file and shellcheck.

## Verification

| head | what | result |
|---|---|---|
| ecf1b72 | `agent-verify full` | `VERIFY full: PASS (7 steps; untested: 19 files)`, shellcheck clean on 455 files |
| 8b04649 | `agent-verify full` | `VERIFY full: PASS (7 steps; untested: 18 files)` |
| 89011fa | `agent-verify full` | `VERIFY full: PASS (7 steps; untested: 16 files)` |
| after T4 | `agent-verify fast`, T4's verify command | PASS; 297, 184, 180, 3694, 247 and 244 tests, no failures |
| after T3 | `agent-verify fast`, T3's verify command | PASS; 654, 180, 983, 64, 82 and 23 tests, no failures |

Only docs changed between d411853 (the reviewed head) and ecf1b72: review-r4.md and two lines of Known limits. No e2e
or formal model applies (plan.md, Defaults taken). The `agent-verify` and `hawthorne` on PATH are the installed release,
so the new code is exercised by the tests, not by this run.

## Tasks and tests

| task | code | tests |
|---|---|---|
| T3 (C-33) | 635eb43 | ea04013 `test-hawthorne-ask-rules.sh` (654); `test-hawthorne-ask-rules-unreadable.sh` (14) |
| T4 (B-71) | e4208b2 | 30ac1e9 `test-hawthorne-overlay-onfailure.sh` (297) |
| T5 | 89011fa | docs only, written by the lead |
| r1 fixes | e157e5c, docs 89a142c | d02ffdc `test-hawthorne-overlay-review-r1-0-9-0.sh` (474) |
| r2 fixes | a0817eb, docs 8b04649 | db15835 `test-hawthorne-overlay-review-r2-0-9-0.sh` (64) |
| r3 fix | 43af2b7, docs d411853 | 10ef881 `test-hawthorne-overlay-review-r3-0-9-0.sh` (27) |

T1 and T2 are S1's: 8ea08f9 and 753c5f4, with their tests 2f945de and 3bb6248.

## Reviews

| round | head | verdict | confirmed | outcome |
|---|---|---|---|---|
| r1 (review.md) | 89011fa | fix-needed | 6: 3 medium, 3 low | all fixed |
| r2 (review-r2.md) | 89a142c | fix-needed | 5 low | 4 fixed; finding 4 (the standalone lint, fails closed) is a known limit |
| r3 (review-r3.md) | 8b04649 | fix-needed | 1 low | fixed |
| r4 (review-r4.md) | d411853 | approve | none | - |

Two choices the lead made, both only tightening or recording:
- r2's finding 4 was left as a known limit. It refuses too much rather than too little, and its fix is in
  `bin/hawthorne`, which no task here owns.
- r3's fix also covers a third loop of the same shape (`set_cands`), which r3 hadn't named.

## Blocked and denied commands

None parked a task. In each case the same work went on by a route the rules allow:
- The gate denied one `git commit` chained with `&&` (T3's implementer). The commit was then made on its own.
- The run guard refused three shell lines that quoted the user's Hawthorne commands, or text it read as one, inside
  docs or test text: T4's test-writer, r1's test-writer, and the lead on these docs. The text was written with the file
  tools instead, as CLAUDE.local.md says to. None of the quoted commands ran.

## For the check-in

- **File the backlog.** A run can't yet (B-58 ships with this release). The nine entries, with detail, are under
  `## Backlog` in review-r4.md.
- The stage's review sat under the spec's name until r3. The run reads it under the stage branch's name
  (`.agent/review/ship/core-0-9-0-s1b-core-0-9-0-overlay.md`), so the lead copied r3's there unchanged before the first
  wrap-up call, and r4 was written there.
- `docs/proposals/T2.md` is T2's brief, filed as D-6.
