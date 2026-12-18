# Decisions — core-0-9-0-overlay

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-9-0-overlay`.

### D-1: How does GUARD_HOOK become a list (C-44): a change of kind, or a second key?   [blocks: T1, the locked edits before S1]  [reversible: costly]
**Status:** decided · **Raised:** 2026-12-17 by spec · **Decided:** 2026-12-17
**Answer (user):** A: GUARD_HOOK becomes kind a. The user changes tests/test-kit-hooks-keys.sh:129 from "GUARD_HOOK s" to "GUARD_HOOK a" before S1. A kit that sets the key on two lines then gets both guards.
**Unblocked:** T1
**Why it matters now:** The answer decides whether you make a locked edit tonight or tomorrow before S1's night. Once a kit uses the new form, undoing it is a MIGRATION change.
**Context:**
- `GUARD_HOOK` is kind `s` today (`lib/adapter.sh:87`), and one path is read (`lib/hawthorne/overlay.sh` `hw_guard_passes`).
- The locked `tests/test-kit-hooks-keys.sh:129` pins `"GUARD_HOOK s"` in R43's list of guard keys, next to the five other guard keys, which are all kind `a`.
- Kind `a` means "a list the kit adds to, after the default" (`lib/adapter.sh:14-15`). With an empty default, a kit's one line reads exactly as now.
- AGENTS.md: kits only add, and nothing switches a guard off.
**Options:**
  A. `GUARD_HOOK` becomes kind `a`. One locked line becomes `"GUARD_HOOK a"`, your edit before S1. One key, the same family as the other guard keys.
  B. Keep `GUARD_HOOK` as `s`, and add `GUARD_HOOKS` (kind `a`) for further guards. No locked edit, but two keys for one idea, and a new name kits must learn.
  C. Defer: C-44 leaves S1 and the plan drops T1's kind change. The default if nobody decides.
**Recommendation:** A, because it keeps one key in the guard keys' own form, and the price is a one-word locked edit. Confidence: high.
  What would change it: if you'd rather make no locked edit before S1.
  If it turns out wrong: we'd see it as kits confused by the kind in review. Undoing it means a MIGRATION row and the same locked line edited back.
**Timeline impact:** A: none, plus one line in tonight's or tomorrow's locked commit. B: none. C: C-44 moves to a later stage.

### D-2: What target date does core-0-9-0-overlay's M2 (merged on main) get?   [blocks: the M2 row, nothing in the plan]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-17 by spec · **Decided:** 2026-12-17
**Answer (user):** B: M2 (S1 merged on main) targets 2026-12-20, leaving a day for fix rounds by day; S2 then runs the night of 2026-12-20, using one spare day. The 2026-12-19 check-in can still merge early. (The brief overstated 0.8.0: 2 of 3 guard or installer stages needed by-day rounds, not every one.)
**Unblocked:** the M2 row, nothing in the plan
**Why it matters now:** The spec skill asks for dates before approval, and kit-status forecasts against them. S2 starts from the base after you merge S1, so M2 is also when S2 can start.
**Context:**
- S1 runs the night of 2026-12-18 (core-0-9-0 D-4 B). S2 is planned for 2026-12-19's night, and S2 depends on S1.
- All five tasks are +1 review. In 0.8.0 every guard stage needed fix rounds by day, and S6 needed r2 to r5 over two days (core-0-8-0's final report).
- The campaign has two spare days in its 12.
**Options:**
  A. 2026-12-19: merged the morning after, before S2's night. It holds only if review r1 and its own fix-round review come back clean.
  B. 2026-12-20: a day for fix rounds by day. S2 then runs on 2026-12-20's night, using a spare day.
  C. Defer: no date, so the row says none and kit-status forecasts nothing for M2. The default if nobody decides.
**Recommendation:** B, because a guard stage hasn't yet merged without a by-day round, and a date we expect to miss misleads the status line. Confidence: medium.
  What would change it: S1's review r1 coming back with no findings.
  If it turns out wrong: we'd see it at the 2026-12-19 check-in, which can merge early and run S2 that night.
**Timeline impact:** A: none if it holds, a slip otherwise. B: S2 a night later, inside the campaign's spare days. C: none.

### D-3: Where does the user's locked-edit commit go: on main, as design.md and R24 say, or on S1's stage branch?   [blocks: M1, moab start for S1, T1]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-17 by planner · **Decided:** 2026-12-17
**Answer (user):** A: the locked edits go on S1's stage branch. The user creates ship/core-0-9-0-s1-core-0-9-0-overlay from main once plan.md is committed, commits the edits there as test(T1), and switches back to main before prep. R24 and design.md's "on main" become "on the stage branch".
**Unblocked:** M1, moab start for S1
**Why it matters now:** On main, the edits turn three locked tests red until S1 merges. `moab start` runs Hawthorne's
preflight, which runs `agent-verify fast` on main and refuses on a FAIL, so the night wouldn't start.
**Context:**
- Red with only the edits: `tests/test-kit-info.sh` (three keys `lib/adapter.sh` lacks),
  `tests/test-kit-hooks-keys.sh:129` (the code says `s`), `tests/test-contract-fold.sh` (the B-58 row).
- Preflight verifies the base (`lib/hawthorne/run.sh:275-277`), `moab start` runs it (`lib/moab/stage.sh:255-262`), and
  `fast` always runs `tests/run.sh` (`lib/verify/modes.sh:30-34`).
- core-0-8-0-install's locked line went on its stage branch too (its plan.md, Needs attention 1).
- Prep doesn't create S1's branch (`lib/moab/stage.sh:191-192`); once it exists, preflight merges main into it.
**Options:**
  A. Stage branch: create it from main once plan.md is committed, commit the edits there as `test(T1): …`, and
     switch back to main before prep. Main stays green; T1 turns the three tests green.
  B. Main, with T1 done by day so main is green first. A day of attended work.
  C. Defer: edits on main as written; preflight FAILs at start and S1 moves a night.
**Recommendation:** A because main stays green. Confidence: high.
  What would change it: a preflight that skipped `tests/run.sh` on an unchanged base.
  If it turns out wrong: preflight says so at start; moving the commit takes minutes.
**Timeline impact:** A: none. B: a day's attended work, M2 at risk. C: S1 a night later.

### D-4: Which lines does the web mock get for the three new keys?   [blocks: T1, T2]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-17 by planner · **Decided:** 2026-12-17
**Answer (user):** A: the web mock gets five added lines: OVERLAY_STAR_PREFIXES=git, OVERLAY_STAR_PREFIXES=mock-metrics log, OVERLAY_STAR_PREFIXES=npm test, one OVERLAY_RULE_REFUSE line (the -f or --force word ERE), and OVERLAY_ASK_RULES=allow. No locked edit.
**Unblocked:** T1, T2
**Why it matters now:** With design.md's values, T2 breaks a locked test. The web mock's `kit_overlay_candidates`
offers `npm test *` (`tests/mocks/web/kit/adapter.sh:13`). With `OVERLAY_STAR_PREFIXES` set to `git` and
`mock-metrics log`, R3 refuses it, so `tests/test-contract.sh:107` (`npm test +sandboxed`) fails.
**Context:**
- test-contract.sh's repo has a `test` script (`:62`), and `hw_needed_unique` keeps the kit's `npm test *` row for the
  command `npm test`.
- R25 wants a web-mock value for every new key; design.md's Components table gives none for `OVERLAY_ASK_RULES`.
- Mocks take added lines (AGENTS.md). The overlay fixture's repos have no `package.json`, so the fixture doesn't move.
**Options:**
  A. design.md's three lines, plus `OVERLAY_STAR_PREFIXES=npm test` and `OVERLAY_ASK_RULES=allow`: five added lines,
     no locked edit.
  B. design.md's lines only, and you change `tests/test-contract.sh:107` at the check-in to expect REFUSED: one more
     locked edit.
  C. Defer: T2's verify fails on test-contract.sh, and T2 to T5 park.
**Recommendation:** A because every locked test stays as it is and each key gets a value. Confidence: high.
  What would change it: wanting a locked test to show the narrowing on a kit candidate (the new tests do it on scratch kits).
  If it turns out wrong: a reviewer says so; removing a mock line is then a locked edit at a check-in.
**Timeline impact:** A: none. B: one more line in the locked commit. C: T2 to T5 a night later.

### D-5: Should R11's and R7's wording be corrected to match design.md before the night?   [blocks: nothing in the plan; T3's review]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-17 by planner · **Decided:** 2026-12-17
**Answer (user):** A: fix the wording by day. R11 gets "apart from R19, R20 and R22", and R7 drops "before the kit's candidates". No behaviour changes.
**Unblocked:** nothing in the plan, T3's review
**Why it matters now:** As written, R11 can't hold beside R19, R20 and R22, and a reviewer reading it literally would
file findings no task can fix.
**Context:**
- R11: with `allow`, the dry run's stdout, the overlay file, the lint and the gate behave "byte for byte as 0.8.3".
  But R22 adds a dry-run row and an allow rule, R19 adds `onFailure` to the overlay, and R20 makes the lint refuse
  0.8.3's overlays.
- R7 says the core's rules are those `hw_needed` prints "before the kit's candidates", but the `hawthorne` and `moab`
  rows come after `OVERLAY_ALLOW_CANDIDATES` (`lib/hawthorne/overlay.sh:146-160`). R7's own list and design.md are right.
**Options:**
  A. The lead adds "apart from R19, R20 and R22" to R11 and drops "before the kit's candidates" from R7, by day. No
     behaviour changes.
  B. Leave the text. This plan records that reading (Needs attention 4), and the reviewer is briefed with it.
**Recommendation:** A because the spec then says what the tests check. Confidence: high. B is safe as the default.
  What would change it: wanting the approved text untouched.
  If it turns out wrong: a review finding against R11, answered from this plan.
**Timeline impact:** none for either.
