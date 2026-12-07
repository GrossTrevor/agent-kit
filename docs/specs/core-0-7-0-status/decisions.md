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

### D-4: May T2's three new keys be added to the two kit-info fixtures that tests/test-kit-info.sh reads?            [blocks: T2]  [reversible: yes]
**Status:** decided-by-hawthorne · **Raised:** 2026-12-07 by hawthorne · **Decided:** 2026-12-07
**Answer (Hawthorne, review in the morning):** Option A. the locked test's header says a new key is one added line in each fixture, and every earlier key-adding T2 did exactly this.
  To reverse: remove the three added lines from tests/fixtures/kit-info-defaults.tsv and tests/fixtures/kit-info-full.tsv in one commit. (cost: one small commit; tests/test-kit-info.sh then fails its two key-list cases until the keys are removed too.)
**Unblocked:** T2
**Why it matters now:** adding the three adapter keys makes two locked cases of `tests/test-kit-info.sh` fail ("every key has its documented default, and no key is missing or extra" and "every key the kit sets is read"; 172 of 174 pass), so `agent-verify fast` is red for T2 and every task after it. plan.md's "Frozen here" lists "the existing fixtures", so the implementer stopped.
**Context:** `tests/test-kit-info.sh:11-13`: "The two expected key lists are fixtures (core-workflow D-5), so a new key is one added line in each, not an edit to this file." The fixtures are `tests/fixtures/kit-info-defaults.tsv` and `tests/fixtures/kit-info-full.tsv`. Every earlier key-adding task added its lines there in its own feat commit (`git log -- tests/fixtures/kit-info-defaults.tsv`: f4cc63c, 32f5d3d, 0a8079e, 41ed495, a08a22b). The test guard does not cover `tests/fixtures/` (no match in `lib/kit-rules.sh` or `hooks/kit-guard-tests.sh`). AGENTS.md requires every new key to be documented and tested; R1 requires the keys. The lines needed in each, after `MIN_DISK_MB` in KA_KEYS order: `REPO_CONFIG_EDIT<tab>`, `REPO_DECISIONS_FILE<tab>`, `FORECAST_WORKDAYS<tab>` (empty values: the demo adapter sets none). Additions only; no existing line changes; no assertion moves.
**Options:**
  A. Add the three lines to each of the two fixtures in T2 — restores a green suite, additions only, as every earlier key did; widens T2's owned files by two fixtures.
  B. Leave the fixtures alone — `tests/test-kit-info.sh` keeps failing two cases, T2 parks, and T4, T12, T16 and everything chained on them wait for the check-in.
  (C. defer — the default is B.)
**Recommendation:** A because the locked test's own header names this as how a key is added, and every earlier key did it. Confidence: high.
  What would change it: a ruling that "existing fixtures" are untouchable even for additions the locked test asks for.
  If it turns out wrong: revert the six added lines in one commit; nothing else reads them.
**Timeline impact:** A: none. B: most of S1 moves to the next night.

### D-5: Update the two planner.md sums in tests/fixtures/render-0.4.0.sha256 for T6's planner paragraph?            [blocks: T6, and T8-T16 and T18 through view.jq/check.sh/write.sh/store.sh]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-07 by hawthorne · **Decided:** 2026-12-07
**Answer (user):** A: the user updated the two planner.md sums and added the header line, at the 2026-12-07 check-in.
**Unblocked:** T6, and T8-T16 and T18 through view.jq/check.sh/write.sh/store.sh
**Why it matters now:** T6 must add the sixth-column paragraph and example to agents/planner.md (R8; the committed tests/test-status-tasksmd-column.sh requires it). Five locked tests render planner.md and compare it with two sums in the locked fixture, so each fails 2 cases until those sums change, and `agent-verify fast` is red. An unattended run can't edit a locked test or fixture (delegation "Must park").
**Context:**
- Failing, only on the planner sums: test-kit-info-render-stack, test-pipeline-isolation, test-pipeline-places-review-r1, test-pipeline-places-review-s4-r2, test-pipeline-specs-untracked (implementer's agent-verify fast: 268 files, 5 fail).
- T6's own test passes 147/147, R31's 2000 generated tables included. The code is committed as c7981af on branch worktree-agent-a22c629f5354c378d, not merged into the ship branch.
- The fixture's header (tests/fixtures/render-0.4.0.sha256:7) says "A later spec that changes a source ... updates this file in the same commit"; core-status-people T8 and core-0-6-1 T6 and T16 did. 0.6.2's locked edits were made by the user (7e0e59d).
- Lines 13 and 27 hold the planner sums. New values, from the implementer's SHOW_SUMS=1 run (a guess until recomputed): web c287062f159aa39d9ba3d3a20c384b7e89aff40d1288dfe4895ffd735a34bbda, workspace 8922c35449bccb8d2df55b74e43e299e9b671c0935e57c5bd27310b662931536.
- The lead's read-only grep while checking this was refused by the run guard (it named the kit's config directory); nothing was changed.
**Options:**
  A. The user replaces lines 13 and 27 with the new sums and adds the header line "core-0-7-0-status T6 added the tasks.md column paragraph to the planner agent, so those two sums are updated.", on the ship branch with T6's merge — the five tests pass; T6 lands at the check-in and the chain behind it runs next night.
  B. Shorten the planner text so the sums don't move — not possible: the T6 test needs a new header, a six-cell example row and a tasks.md line.
  (C. defer — T6 stays parked, and every task behind it on the shared files waits.)
**Recommendation:** A because it is what the fixture's header prescribes and earlier specs did the same. Confidence: high.
  What would change it: planner.md changing again before release (recompute with SHOW_SUMS=1 then). If it turns out wrong: the five tests fail loudly on the next agent-verify fast; undoing it is a one-file revert.
**Timeline impact:** A: T6 and the tasks behind it move to the next night. C: core-0-7-0-status stalls until decided.

### D-6: Should an auto-done milestone's detail read `done <date> (phase merged)`, as the locked test pins, or `(by phase merged)`, as design §9 writes it?            [blocks: T14]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-07 by hawthorne · **Decided:** 2026-12-07
**Answer (user):** Confirmed option A, by the user at the 2026-12-07 check-in: keep `done <date> (phase merged)` / `(stage prod)` as the locked test pins; design.md's example loses its "by" later.
**Unblocked:** T14
**Answer (Hawthorne, review in the morning):** Option A. the locked test pins `(phase merged)`, the meaning matches design §9, and message wording is inside the delegation rules.
  To reverse: the user edits tests/test-status-milestones-auto.sh's is_done regex at a check-in to expect "(by <phase|stage> <p>)", then ms_status in lib/status/render.jq adds "by ". (cost: about ten minutes and one agent-verify fast run; no data or state changes.)
**Why it matters now:** T14 is built and green with `(phase merged)` / `(stage prod)`. The two sources disagree, so one has to give; the test is locked tonight.
**Context:** design.md:178 gives `done 2026-12-08 (by phase merged)`. The committed test `tests/test-status-milestones-auto.sh:85` (`is_done`) asserts ` · done <date> \(<phase|stage> <p>\)`, with no "by"; its own header comment (:12) says "by phase", so the omission looks accidental. Only the test checks this text; no other locked test, skill or doc reads it (grep of `by phase` across specs and `lib/status/`). The delegation rules put message wording in "May decide". Changing the test is the user's, at a check-in (AGENTS.md D-1, R45).
**Options:**
  A. Keep `(phase merged)` / `(stage prod)` as built — matches the locked test; design.md's example gets one word fixed later; no code change.
  B. Switch to `(by phase merged)` — needs the user to edit the locked test at a check-in first, then a one-line change in `lib/status/render.jq`'s `ms_status`.
  (C. defer — T14 parks and T16, T18, T20, T22 and T23, which depend on it, wait a night.)
**Recommendation:** A because it ships tonight with a green, locked test and the meaning is the same; B stays a one-line change. Confidence: high.
  What would change it: the user preferring the design's wording for the release notes or skills.
  If it turns out wrong: the user sees it in the morning report; undoing is a locked-test edit at the check-in plus one line in render.jq, about ten minutes.
**Timeline impact:** A: none. B: none tonight; one small task at a later check-in. C: the rest of S1c slips a night.

### D-7: May the user change one synthetic email in the locked tests/test-kit-info-bug-report.sh so tests/test-clean.sh passes?            [blocks: T20, T22, T24]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-07 by hawthorne · **Decided:** 2026-12-07
**Answer (user):** Option A, by the user at the 2026-12-07 check-in: change ops at corp-synth.invalid on line 273 of tests/test-kit-info-bug-report.sh to ops@example.invalid (a locked edit the user approves), then merge T20's code (abb91fc) and run its verify.
**Unblocked:** T20, T22, T24
**Why it matters now:** T20's code is done and its own test passes 188 of 188, but `agent-verify fast` fails on the ship branch: `tests/test-clean.sh` ("no real email addresses") flags `ops at corp-synth.invalid` in the committed T20 test. A committed test is locked, so the run can't fix it, and every later `agent-verify fast` on `ship/core-0-7-0-s1c-core-0-7-0-status` fails the same way until it changes.
**Context:** `tests/test-kit-info-bug-report.sh:273` (commit 246165f, merged to the ship branch as 676e3fc) puts `ops at corp-synth.invalid` in the corpus that checks `report_scrub` is byte-identical to 0.6.2's. `tests/test-clean.sh:22` allows only `@example.(invalid|com|org)` and `@anthropic.com`. The address is synthetic (`.invalid` TLD), but the scanner is right not to know that. The line's purpose is only to have some email in the corpus. AGENTS.md (Tests, D-1, R45): edits to a locked test are the user's, at a check-in. The implementer's branch `worktree-agent-aaa07814e5f26e24d` (abb91fc) is ready to merge after the edit; its run: 274 of 277 pass, and all 3 failures come from this line.
**Options:**
  A. At the check-in, the user changes `ops at corp-synth.invalid` on line 273 to `ops@example.invalid`; the next stage merges abb91fc and runs T20's verify — one-word edit, test meaning unchanged.
  B. The user removes line 273's email from the corpus — also clears it, but the byte-identical check loses its email case.
  (C. defer — T20, T22 and T24 stay parked, and the ship branch's `agent-verify fast` keeps failing on test-clean.)
**Recommendation:** A because it keeps the test's coverage and only swaps a domain for the one the scanner reserves for this purpose. Confidence: high.
  What would change it: test-clean.sh being meant to allow every `.invalid` address (then the scanner, not the test, would change, which is a loosening and the user's call).
  If it turns out wrong: the T20 test fails its byte-identical email case after the edit; undoing is reverting the one-word change.
**Timeline impact:** A or B: T20 lands at the next stage, about 20 minutes plus verify; T22 and T24 follow it. C: they slip until it's answered.
