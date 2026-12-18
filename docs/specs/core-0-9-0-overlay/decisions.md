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
