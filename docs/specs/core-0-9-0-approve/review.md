fix-needed

# Review r1: ship/core-0-9-0-s2-core-0-9-0-approve at a3722ec, against main

Spec: docs/specs/core-0-9-0-approve/ (R1 to R28, D-1 A to D-5 A). Four ways past C-32 are shown below, one of them
with nothing needed from the user. C-39 and Moab's flags hold up. Repros are in `.agent/review/`; each prints BUG and exits 1
while its finding stands, so it also checks the fix. Run them with `bash <path>`; they use scratch repos and a scratch HOME.

## Findings

- [confirmed] high, lib/hawthorne/session.sh:299 (also :30, :362 and lib/hawthorne/report.sh:74): the supervisor runs a command the lead wrote, outside the sandbox, and the approved copy is then forged with its record. R15, D-1 A. Repro: repro-0-9-0-approve-r1-grace-eval.sh. Source: claude.
  `grace=$(cat stop.grace)` goes into `(( ... >= grace ))`, and bash evaluates a variable's text as an expression, command
  substitution in a subscript included. The repro's lead writes only in `.agent/hawthorne/`; the supervisor rewrites the copy
  and `record.json`, `hw_check_copy` passes, and session 2 runs with the forged rule. `.heartbeat_seconds` does the same when a
  resumed run's supervisor starts, and `.gate_lines_at_start` in the report (repro-0-9-0-approve-r1-log-symlink.sh, second
  part). Text that isn't an expression kills the supervisor instead ("unbound variable"). These lines are older than the
  branch, but C-32's promise rests on the lead not reaching `~/.local/state`, and this reaches it.
  Fix: accept digits only before any arithmetic: `[[ "$grace" =~ ^[0-9]{1,9}$ ]] || grace=1200`; read `.heartbeat_seconds`
  and `.gate_lines_at_start` with jq as `(... | numbers | floor) // 0`. report.sh is S4's file, so its line may go to the
  backlog, but the two in session.sh belong here.

- [confirmed] medium, lib/hawthorne/session.sh:222: plain `resume` accepts a run forged overnight, through R9's "no copy yet" path. R6, R9, D-2 A ("A forged approval can't get through"). Repro: repro-0-9-0-approve-r1-forged-current.sh. Source: claude.
  The lead writes a second run file under a new id, whose `.approved.sha` is the hash of its own overlay, then the overlay and
  `.agent/hawthorne/current`. No copy exists for that id, so resume writes one from the live overlay and launches, and the
  output says only "approved <at>, in your shell". Resume with the real id refuses. The report tells the user to type
  `hawthorne resume` with no id (report.sh:56). Moab takes the id from campaign.json, also in `.agent/` (read, not run).
  The forged overlay still has to pass the lint, so it can add allow rules, not switch the sandbox off.
  Fix: option A of the brief below. It narrows R9, so it needs that decision. By reading, the committed R9 cases stay green:
  in each, no other run of that repo has a copy.

- [confirmed] medium, lib/hawthorne/session.sh:239: `resume --budget` hashes and copies the live overlay again after checking it, so an overlay swapped in between becomes the approved copy. R6, R8, R15. Repro: repro-0-9-0-approve-r1-budget-race.sh, 10 of 10 tries. Source: codex, both calls; repro by claude.
  The repro uses no stub: a process polls the run file for the new budget, then swaps the overlay. The swapped overlay was
  never linted or approved, so by reading its sandbox block isn't checked either. It needs a process that outlives the night's sessions.
  Fix: in the budget branch, record `hw_approval_hash_of "$dir/settings.json"` and rewrite only `record.json` (R8 says "rewrite
  the copy's record"). The `hw_check_copy` at :242 then refuses a swapped overlay.

- [confirmed] medium, lib/hawthorne/overlay.sh:478: in a workspace, resuming through a symlinked path skips R6's refusal. R6, R7. Repro: repro-0-9-0-approve-r1-symlink-key.sh. Source: claude.
  `$MAIN` is the logical path there (`kc_find_root` uses `pwd`), and `<key>` hashes it as it is. A run started from the real
  path and resumed through a symlink has no copy under the second key, so resume writes one from the changed overlay without
  asking for `--new-overlay`, and the run has two copies. A single repo isn't affected: git prints the real path.
  Fix: hash the physical path, `$(cd "$MAIN" && pwd -P)`, and fail if that fails.

- [confirmed] low, lib/hawthorne/overlay.sh:539: `--new-overlay`'s diff, the approval line (:532) and resume's refusal (session.sh:228) print text from the checkout with its terminal escapes. R7, R2. Repro: repro-0-9-0-approve-r1-diff-escapes.sh. Source: claude.
  The lint passes a rule holding ESC, so one rule can erase the line above it, and the diff is the only place the user sees
  what was added. The repo strips control characters elsewhere (`hw_clean`, `hw_warn_notifier`).
  Fix: pipe the three through `tr -d '\000-\010\013-\037\177'`.

- [confirmed] low, lib/hawthorne/session.sh:228 (also :236 and :242): for a campaign stage, the refusal names a command that refuses. R6, R25. Repro: repro-0-9-0-approve-r1-stage-message.sh. Source: claude.
  `moab resume demo` prints "hawthorne resume <run> --new-overlay". That one answers "From your own shell: moab resume demo",
  without the flag, which refuses again. `cmd_approve` already words this per campaign.
  Fix: when `.campaign.name` is set, name `moab resume <campaign> --new-overlay`. Keep the hawthorne form for plain runs, which
  the committed tests read. tests/test-moab-flags-0-9-0.sh looks only for the flag.

- [confirmed] low, tests/test-hawthorne-approved-copy.sh: no test needs R4's own check, the approval hash recomputed over the copy (overlay.sh:508 to 510). R4. Repro: repro-0-9-0-approve-r1-mutation.sh rehash. Source: claude.
  With the comparison replaced by `true`, all three copy tests pass (601, 525 and 92 assertions). The code is right:
  repro-0-9-0-approve-r1-copy-race.sh swaps the overlay while the copy is being made and start refuses; with REPRO_MUTANT=1,
  start goes ahead and only the supervisor stops the run.
  Fix: that case, in a new test file.

## Dropped

- [dropped] The scope changed overnight isn't caught before the next session (codex, P1, overlay.sh:526). Real: a session that raises `budget_seconds` and leaves `.approved.sha` alone gets a second session (repro-0-9-0-approve-r1-scope.sh). But R11 lists exactly the three checks the code makes, R15 is about the allow list, 0.8.3 is the same, and the next resume refuses it. In the backlog.
- [dropped] The gate and the guard append to `gate.log` through a symlink the lead can make (claude). Real, and a denied command's text then runs from a startup file (repro-0-9-0-approve-r1-log-symlink.sh), but it is older than this branch and only makes the copy unusable, which denies. In the backlog.
- [dropped] `start`, `--new-overlay` and the no-copy path lint the live overlay, then copy it, so a swap of both the overlay and `.approved.sha` in between would go in without the lint (claude). No repro: unlike `--budget`, nothing visible tells a process when to swap.
- [dropped] A checkpoint loop that never ends (claude). Each checkpoint needs N more finished tasks than at that session's launch, so parking a parked task again counts 0 and stalls as before.
- [dropped] A stop that loses to a checkpoint (claude). `next` replaces only a would-be task or spec, and the supervisor reads `.stop_reason`, the stop file and `next` before the checkpoint.
- [dropped] The change report's guard item, hooks/hawthorne-gate.sh (claude). R14 names it. Deleted tests and dependency changes: none.

## Checked

- Verify: `full-01-extra-tests-run-sh.log` ends "# tests 375, # pass 375, # fail 0", shellcheck on 460 files included. The
  change report lists the files as untested only because no stack module covers shell.
- Fail-open paths in `hw_approved_dir`, `hw_write_approved`, `hw_check_copy` and the gate: every substitution is checked, a
  `die` in the subshell reaches the caller through `|| exit 2`, and empty hashes never compare equal.
- Mutants killed: `copy-sha`, `stall-reset`, `budget-check`.
- With `HAWTHORNE_APPROVED` unset, the gate's only new work is the one test. Set, even to nothing, it denies on any bad file.
- `next` with `.per_session` null is pinned byte for byte against 0.8.3. A run file without the new fields reads as off.
- Moab: an unknown flag and the refusal inside Claude Code come before any state changes.
- The release notes' test list matches `git diff --name-only main HEAD -- tests/` (five new, two locked edits by the user). All
  five are mode 100755. The notes and MIGRATION.md match the code, except that findings 1 to 4 are ways around "a run whose
  overlay, copy or recorded approval changed stops" and "refuses until it is run with `--new-overlay`". Add this round's new
  test files to the list.
- No `[advisory]` lines.

Codex second opinion: run. `codex review --base main` gave two findings (one confirmed, one dropped); `codex exec` gave the
confirmed one again. Codex's sandbox is read-only, so it ran no tests.

## Decision the second finding needs

For the lead to file or decide (the same text is in `.agent/tmp/brief-approve-r1-no-copy.md`):

### D-6: When a resumed run has no approved copy, does resume write one by itself?   [blocks: T1's fix round]  [reversible: yes]
**Why it matters now:** R9 lets a run forged overnight through plain `resume`, which D-2 A says can't happen. The fix narrows R9.
**Context:**
- The lead can write a new run file, the overlay and `current`. Resume finds no copy for that id and writes one from the live overlay (`lib/hawthorne/session.sh:222`). Shown by `.agent/review/repro-0-9-0-approve-r1-forged-current.sh`.
- The report tells the user to type `hawthorne resume` with no id (`lib/hawthorne/report.sh:56`). Moab takes the id from its own state file, also in `.agent/`.
- R9 names two honest cases: a run started before 0.9.0, and a copy that was removed.
**Options:**
  A. When this repo's approved directory holds another run's copy but has no directory for this run, refuse unless `--new-overlay` is given. Otherwise do as R9 says. A few lines. A run 0.8.3 started needs the flag if a 0.9.0 run came after it.
  B. Keep R9, print that no copy existed, and list it as a known limit.
**Recommendation:** A, because it keeps D-2 A's promise at the cost of one flag in a rare case. Confidence: medium.
  What would change it: resuming old runs after newer ones turning out to be common.
  If it turns out wrong: the refusal names the flag, and removing the check is one condition.
**Timeline impact:** A: none, it fits in this fix round. B: none.

## Backlog

- follow-up: The supervisor doesn't recompute the approved scope before a session
  `hw_check_copy` compares two stored hashes. Adding `hw_approval_hash_of "$copy"` against `.approved.sha` would stop a run whose
  budget, spend cap, delegation or scope was changed overnight. It adds a fourth check to R11. Repro: repro-0-9-0-approve-r1-scope.sh.
- follow-up: The run's hooks and supervisor write through symlinks in .agent/hawthorne
  `gate.log` (both hooks), and by reading the stream files, `pid`, `alive` and `stop`, are opened by path in a directory the
  lead can write, from outside its sandbox. Refuse a symlink there before writing. Repro: repro-0-9-0-approve-r1-log-symlink.sh.
- follow-up: The morning report evaluates .gate_lines_at_start as an expression
  lib/hawthorne/report.sh:74, if S2's fix round leaves it to S4. Same repro, second part.
- limit: Nothing checks that the user's sandbox write list leaves out the approved copies' directory
  Already in the release notes' Known limits and design.md.
- limit: Old approved copies are never removed
  Already in the release notes' Known limits; `kit-info tidy` could list them.
