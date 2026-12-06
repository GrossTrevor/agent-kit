# Decisions — core-0-7-0-status

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-7-0-status`.

### D-1: Should `kit-info bug-report --cmd` run the failing command, or only read output the user pipes or names?   [blocks: T19, T20]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-06 by claude · **Decided:** 2026-12-06
**Answer (user):** A, by the user, 2026-12-06: bug-report never runs the failing command. --cmd is its text only, and the output comes from --output-file or stdin. Checked during /decide: the shell guard's production rule lets a quoted --cmd argument through but refuses the piped form.
**Unblocked:** T19, T20
**Why it matters now:** repo D-6 A asks for "the failing command's output" without saying how. Running it would let kit-info run a command the guards never see in command position; T19 and T20 differ by option.
**Context:**
- The guards judge a command by its position on the line (AGENTS.md, `HW_C`); inside a quoted argument it isn't there. Guess, not tested: `kit-info bug-report --cmd '<x>'` hides `<x>` from both guards.
- Reports come after a failure the user already saw (repo D-6), so the output exists.
**Options:**
  A. Never run it: `--cmd` is text; output comes from `--output-file` or stdin (`<cmd> 2>&1 | kit-info bug-report --cmd '<cmd>'`). A little more typing.
  B. Run it with `bash -c`. One step, but RD-6 becomes a guard row (+1 review, new guard cases).
  C. Defer: ship without `--cmd`; the default is A.
**Recommendation:** A because the guards keep seeing the command where they look. Confidence: high.
  What would change it: a guard that already refuses commands passed as arguments.
  If it turns out wrong: piping feels awkward; a run mode later is one flag and a guard review.
**Timeline impact:** A: none. B: about one more task and a review round. C: none.

### D-2: What target date should core-0-7-0-status's one milestone (merged to main) have?   [blocks: spec]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-06 by claude · **Decided:** 2026-12-06
**Answer (user):** A, by the user, 2026-12-06: M1 (the status rows and the kit-info additions merged to main) targets 2026-12-09, the roadmap's v0.7.0 date, as requirements.md's table already has it.
**Unblocked:** spec
**Why it matters now:** the target decides whether kit-status calls this spec on track or at risk, and I can't invent a date you didn't give.
**Context:**
- The roadmap targets 2026-12-09 for all of v0.7.0, as an estimate (`docs/specs/roadmap-1-0/requirements.md`, Milestones).
- This spec is about 13 points; repo D-9 put v0.7.0 at about 25, with IB-7, IB-5, IB-12 and REL-0.7.0 still to spec.
- Today is 2026-12-06; recent stages took a night plus a fix round each.
**Options:**
  A. 2026-12-09, the roadmap's date. The rest of v0.7.0 likely slips, and kit-status shows it.
  B. `none`: no at-risk warnings for this spec.
  C. Defer: the spec keeps A's table until you edit it and run `kit-status sync`.
**Recommendation:** A because it reuses a date you set, and kit-status flags at once if it can't hold. Confidence: medium.
  What would change it: wanting 12-09 kept for the whole release, so this spec needs an earlier date only you can pick.
  If it turns out wrong: an at-risk line; moving it is one table edit and a sync.
**Timeline impact:** none for any option; the date only changes what kit-status reports.

### D-3: R33 keeps every output 0.6.2's when no new input is present, but six rows change outputs without one. Which wins?   [blocks: review, T24]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-06 by planner · **Decided:** 2026-12-06
**Answer (user):** A, by the user, 2026-12-06, at S1's prep: the six rows win, and R33 excepts them.
**Unblocked:** review, T24
**Why it matters now:** the reviewer and Codex read R33 as written and would flag intended rows as regressions; T24's notes must say which changes are meant.
**Context:**
- R33's new inputs: the two columns, the three keys, a repo log, a `READY —` qualifier, `--all`.
- With none present: an answer unblocks a task (R9); init parks it, `questions` grows (R10, R11); an untracked spec's detail exits 0, not 2 (R17, `lib/status/render.sh:20`); a hand-blocked task puts a milestone at risk (R23); a pr-open spec "needs reviewers" (R26).
- No locked test pins the old output of any of these (planner's grep of `tests/`), so the locked-test clause holds either way.
**Options:**
  A. The specific rows win; R33 covers what no row changes. T24 names the six as behaviour changes.
  B. Gate the six behind a key or flag: names the spec lacks (campaign "Must park"), about two more tasks.
  C. Defer: the run follows A.
**Recommendation:** A because each row states its change, and the locked tests hold. Confidence: high.
  What would change it: a kit script relying on exit 2 from `kit-status <slug>` for an untracked spec.
  If it turns out wrong: that script misreads exit 0; R17 moves behind a flag in a patch.
**Timeline impact:** A, C: none. B: about two tasks, up to a night.
