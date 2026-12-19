fix-needed

# Review r2: ship/core-0-9-0-s2-core-0-9-0-approve at 1f60ff6, against main

Spec: docs/specs/core-0-9-0-approve/ (R1 to R28, D-1 A to D-6 A). Focus: r1's fix round, 8f687fd to 1f60ff6. All seven r1
findings are closed as reported: their repros print no BUG. A variant of finding 2 still gets through with no race, and
variants of findings 1 and 3 get through when a process outlives the night's sessions. The fix round loosened nothing
else that I could show.

Repros are in `.agent/review/`; each prints BUG and exits 1 while its finding stands. Run them with `bash <path>`. The fixes
below were tried together on a scratch copy (`repro-0-9-0-approve-r2-fix-check.sh`): the four repros go quiet, and the eight
test files listed under Checked stay green.

## Findings

- [confirmed] medium, lib/hawthorne/overlay.sh:474 (with lib/hawthorne/session.sh:224): plain `resume` still accepts a run forged overnight when its id is `.`, `..` or empty. D-6 A, D-2 A. Repro: repro-0-9-0-approve-r2-dot-run-id.sh. Source: claude; codex found it too, in both calls (it says high).
  The lead writes `current` as `run-.` and a run file `run-..json`. The copy's directory is then `<key>/.`, which exists, so
  `hw_refuse_other_runs` returns early, and resume copies the live overlay and launches on the forged rule. The message reads
  "run . resumed". No race and no leftover process is needed: only the plain `resume` the report tells the user to type.
  Medium, as r1 rated the same hole: the forged overlay still has to pass the lint.
  Fix: in `hw_approved_dir`, before the path is built, fail unless `$RUN` matches `^[0-9]{8}T[0-9]{6}Z$`, the only form
  `init` makes. Don't print the id. Every caller already refuses when that function fails.

- [confirmed] medium, lib/hawthorne/session.sh:409 (also :404, :30, and lib/hawthorne/report.sh:74 and :311): the supervisor still runs a command the lead wrote, when a leftover process puts the value back between the cleaning and its use. R15, r1's finding 1. Repro: repro-0-9-0-approve-r2-clean-race.sh. Source: claude.
  `hw_sane_numbers` cleans the file, then each use reads the file again. The repro's leftover writes only in
  `.agent/hawthorne/`. It gets `.restarts` evaluated before the second session, and `.gate_lines_at_start` or
  `.budget_seconds` while `hw_finalize` writes the report; both times the command's parent is `hawthorne _supervise`. The
  second window is long: the heartbeat and most of the report come between. The release notes say that the supervisor
  resets such a number "before it or the report uses it", which isn't so here, and their known limit names only a report
  run by hand.
  Fix: check the text that arithmetic gets, not the file. A helper in run.sh reads a value once and prints digits or 0:
  `v=$(st -r "$1"); [[ "$v" =~ ^[0-9]{1,10}$ ]]`. Use it at those five places. report.sh is S4's file: if its two lines
  stay out of this stage, correct the release notes' sentence and widen the known limit to the supervisor's own report.

- [confirmed] low, lib/hawthorne/session.sh:134 and :333: a number that is missing, or NaN, isn't reset. R15, r1's finding 1 ("text that isn't an expression kills the supervisor"); release notes, "A budget that isn't a number becomes 0, which stops the run". Repro: repro-0-9-0-approve-r2-missing-number.sh. Source: claude.
  `fix` skips a key that isn't there, also the ones it never lets be null. Without `.budget_seconds` the next session has no
  deadline, where a text stops the run. Without `.heartbeat_seconds`, a resumed run's supervisor dies on "null: unbound
  variable" at :347. NaN in `.budget_seconds`, which jq reads and prints as `null`, kills it at :333 in the middle of a
  session: no deadline, no report, and `hawthorne stop` finds no run.
  Fix: let the five that init always writes (heartbeat_seconds, restarts, budget_seconds, used_seconds, spent_usd) get their
  default when missing, and have `hw_deadline` print 0 for `null`. Leave `gate_lines_at_start` as it is: adding it when it's
  absent fails the committed tests/test-hawthorne-session-time-0-9-0.sh, "the optional fields absent".

- [confirmed] low, lib/hawthorne/session.sh:273: `resume --budget` can record a forged scope as approved. D-2 A, R8, and the comment at :268. Repro: repro-0-9-0-approve-r2-budget-scope-race.sh, 8 of 19 tries. Source: claude.
  `hw_check_approved` checks the scope over the run file, and the new hash is worked out later over the file as it is by then.
  A leftover process that waits for resume's own rewrite of the run file changes the delegation rules in between, and from
  then on every resume accepts them. The window was about 0.06 s here. 0.8.3 had it too, but these lines are new and say they prevent it.
  Fix: read the run file once into a variable, refuse unless `hw_approval_hash_of` over the copy and that text equals
  `record.json`'s `.approval`, and work out the new hash from the same text. That also drops the temp file in
  `.agent/hawthorne/`, which such a process could write.

## Dropped

- [dropped] `hw_sane_numbers` makes a spend, or a `--max-usd`, under $0.001 zero (codex, medium). True of the filter, but `hw_classify_end` works the spend out again from the whole stream after each session, so at most a tenth of a cent is ever forgiven. A cap that small can't pay for a session.
- [dropped] Four mutants survive the fix round's tests (claude, repro-0-9-0-approve-r2-mutation.sh): no cleaning in `hw_finalize`, none in `cmd_resume`, none at the top of the loop, and `--budget` hashing the live overlay. The first three are covered by the cleanings next to them. For the last, the closing `hw_check_copy` still refuses a swapped overlay. No requirement is left untested by it.
- [dropped] The run's directory exists without `settings.json`, so resume writes a copy without the flag (claude). D-6 A says "no directory for this run", and the lead can't make one except through the first finding.
- [dropped] `--budget` writes the record before the run file, so a failure in between leaves them apart (claude). The next resume refuses, names the fix, and no time was added.
- [dropped] The change report's guard item, hooks/hawthorne-gate.sh (claude). R14 names it, and the fix round didn't touch it. Deleted tests and dependency changes: none.

## Checked

- r1's repros at this head: grace-eval, forged-current, budget-race, symlink-key, diff-escapes, stage-message and copy-race
  all print 0 bugs. `scope` and `log-symlink` still show theirs, which r1 put in the backlog and the release notes list.
- Finding 1's other places: `stop.grace` is digits only, with `10#`; `hw_deadline`, the spend cap and the checkpoint are jq
  arithmetic, so a text can't reach bash through them, only `null` (third finding).
- `hw_sane_numbers` and the approval hash (repro-0-9-0-approve-r2-probes.sh): caps of 25.50, 0.25 and 100 keep the hash through
  a start, two resumes and `--budget`. Six changed budgets and caps, texts included, are refused at resume, none cleaned
  back into the approved value. `.segment_started` keeps epoch times: mutating that bound fails 22 assertions.
- `hw_write_record` called directly: 700, 600 and 600 under umask 000 and 022, since `mktemp` makes 600. A record that can't be
  written refuses, with no time added and the same approval. No temp file is left.
- `hw_refuse_other_runs`: a directory that can't be listed refuses, and no copy is written. Anything else in there counts as
  another run, which only asks for the flag.
- Tests run here, one at a time. On this head: approve-review-r1 (438 pass). On the patched scratch copy, which differs only by
  the fixes above: approve-review-r1 (438), session-time (76), resume-budget-record (92), approved-copy (601),
  approved-copy-sessions (525), per-session (440), moab-flags (491) and overlay-cross-session (184), 0 failures.
- Verify: `agent-verify full` hasn't been run on this head; the lead runs it. `agent-verify diff` was run.
- The release notes' test list matches `git diff --name-only main HEAD -- tests/`: seven new files, all mode 100755, and the
  two locked edits. Add the next round's. Apart from the two sentences named in the second and third findings, the notes and
  MIGRATION.md match the code.
- No `[advisory]` lines.

Codex second opinion: run. `codex review --base main` gave one finding, the first above. `codex exec` gave that one and the
dropped spend one. Codex's sandbox is read-only, so it ran no tests.

## Backlog

r1's entries still stand (docs/specs/core-0-9-0-approve/review.md), as do those the release notes' Known limits name. New:

- follow-up: hw_clean lets C1 control characters through
  U+009B, which some terminals read as ESC [, passes the overlay's lint and reaches `--new-overlay`'s diff. `hw_clean`
  (lib/hawthorne/report.sh:12) is older and shared. Repro: repro-0-9-0-approve-r2-probes2.sh, part 2.
- follow-up: A campaign stage whose time is used up is told to run a command that refuses
  session.sh:280 names `hawthorne resume <run> --budget 2h`, which refuses for a stage, and `moab resume` has no `--budget`.
  As in 0.8.3. Repro: repro-0-9-0-approve-r2-probes2.sh, part 3.
- follow-up: Moab's preflight puts .budget.days from campaign.json into bash arithmetic
  lib/moab/stage.sh:222, in the user's shell, with a file in `.agent/` that a lead can write. The same kind as r1's finding 1.
  By reading, not shown; older than this branch.
