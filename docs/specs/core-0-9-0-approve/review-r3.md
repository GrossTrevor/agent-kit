approve

# Review r3: ship/core-0-9-0-s2-core-0-9-0-approve at ce0124b, against main

Spec: docs/specs/core-0-9-0-approve/ (R1 to R28, D-1 A to D-6 A). Scope: r2's fix round only, 44dd91b to ce0124b. Earlier
rounds: review.md (r1) and review-r2.md (r2). r2's four findings are closed, apart from finding 2's part (b), the two lines
in lib/hawthorne/report.sh, which stage S4 owns. No new defect in this branch's code. One known limit should be worded
wider (first Backlog entry). `agent-verify full` hasn't been run on this head: the approval doesn't stand in for it.

Repros are in `.agent/review/`; run them with `bash <path>`. Each prints BUG for a wrong behaviour it shows.

## r2's findings

1. Closed. repro-0-9-0-approve-r2-dot-run-id.sh: 0 bugs. The ids `.`, `..` and empty are refused, and no session runs.
2. Closed in session.sh. repro-0-9-0-approve-r2-clean-race.sh: part (a) is clean, part (b) still shows its BUG, on purpose.
3. Closed. repro-0-9-0-approve-r2-missing-number.sh: 0 bugs.
4. Closed. repro-0-9-0-approve-r2-budget-scope-race.sh: 0 of 19 tries, where r2 had 8. The changes landed in all three places:
   the first check, the one-read check and the check afterwards.

r1's seven finding repros also print 0 bugs on this head (repro-0-9-0-approve-r3-r1-again.sh).

## Findings

No `[confirmed]` findings.

## Dropped

- [dropped] A stop asked for in the pause after a checkpoint launches one more lead session (codex review, P2; lib/hawthorne/session.sh:430). Real, but older: repro-0-9-0-approve-r3-stop-in-gap.sh shows the same on main, after a lead that ended with work left. The checkpoint copies that path. The pause is 5 s, and the extra session is told to stop by its first `hawthorne next`. In the backlog.
- [dropped] A checkpoint can launch another session after the time budget is used up (codex exec, P2; lib/hawthorne/session.sh:423). Not shown for a real run. Codex called `cmd_next` on a made-up file. In the supervisor, every tick checks the deadline before it looks whether the session has ended, so a budget used up by then stops the run: the same script's last two cases, on main and here, launch no further session. By reading, not shown: only a budget that runs out in the pause itself gets one, which its first tick stops, as on main.
- [dropped] The change report's guard item, hooks/hawthorne-gate.sh (claude). R14 names it, and this round didn't touch it. No deleted tests, no dependency changes.

No `[advisory]` lines.

## Checked

All in repro-0-9-0-approve-r3-probes.sh (0 bugs) unless it says otherwise.
- `hw_deadline`: 252 combinations of budget, used time and session start, fractions included, give the same stop decision as
  main's. With no session going it prints nothing, so `next` is unchanged there. The change affects only text, null, NaN and
  numbers past the cap, which now stop the run. A normal run still stops for `budget`.
- `hw_int`: used where bash arithmetic reads `.restarts` and `.heartbeat_seconds`. The cleaning allows at most 1e9, so ten
  digits always fit. A value put back later reads as 0: no heartbeat, or a prompt that says `run` instead of `resume`.
- The five defaults: a run prepared, approved and run by main's code, with a cap of 25.50, then upgraded in place and resumed
  here. It keeps its approval hash, cap, used time and spend, gets its copy, and takes `--budget 1h` after that.
- The `--budget` block's refusals:
  - Scope changed before the read: no time added, the record is as it was.
  - Scope changed after the read: the record and the run file both hold the new budget, with a hash over the approved scope.
    No session starts, and a plain resume refuses too.
  - The command it names works (`hawthorne approve`, then `resume <run> --new-overlay`), and the hour is there once.
    Putting the approved scope back and resuming plainly works too.
- The run id check: `start`, `resume`, `hw_check_copy` and each session launch go through `hw_approved_dir`. `init` is the only
  place that makes an id, with `strftime("%Y%m%dT%H%M%SZ")`, and Moab uses that one. Five clocks from 1970 to 9999 pass.
  Bash's `$` matches only at the end of the text, so a trailing newline doesn't get through.
- The used-up-time check: accepts 1 to 9999999999. A used-up budget refuses, and the command that it names goes ahead.
- Release notes: the changed paragraph matches the code. The known limit on report.sh:74 and :311 is true as far as it goes: both
  lines still evaluate the values, the supervisor resets them first, and part (b) shows the command running under it. It is
  too narrow about the report by hand (Backlog). The test list matches `git diff --name-only main HEAD -- tests/`: eight new
  files, all mode 100755, and the two locked edits.
- Tests run here: test-hawthorne-approve-review-r2-0-9-0.sh (218 pass, 0 fail) and test-clean.sh (3 pass). shellcheck -x -S style is clean on the
  new test and the three changed lib files. No other suite was run, and no mutants this round.
- `agent-verify diff` was run: 23 files, one needing attention (above). The verify logs say nothing about this head yet.

Codex second opinion: run, both calls. `codex review --base main` gave one finding and `codex exec` one; both are dropped above.
Codex's sandbox is read-only, so it ran no test suite.

## Backlog

r1's and r2's entries still stand, as do those the release notes' Known limits name. New:

- limit: `hawthorne report` by hand evaluates the two values on any run, not only one whose supervisor died
  Release notes, Known limits: "on a run whose supervisor died" is too narrow. After a run that finished properly, a process the
  lead left can still write the run file, and the user's `hawthorne report` then runs the command in the user's own shell.
  Repro: repro-0-9-0-approve-r3-report-by-hand.sh, the same on main. Suggested text: "`hawthorne report` by hand has no reset
  at all, on any run." A docs change the lead can make without another round; the code fix stays in S4.
- follow-up: The supervisor doesn't look for a stop between two lead sessions
  A stop in that pause, after a checkpoint or after a lead that ended with work left, still launches one session. As in 0.8.3.
  Fix: check the stop file, `HW_TERM` and the time left at the top of the loop, before `hw_segment`.
  Repro: repro-0-9-0-approve-r3-stop-in-gap.sh.
