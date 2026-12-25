# Decisions — core-0-9-1

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-9-1`.

### D-1: How does 0.9.1 settle B-115, the guard's rule past 32 levels of nesting?            [blocks: T2, plan]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-24 by spec · **Decided:** 2026-12-24
**Answer (user):** A. Leave the past-depth code alone: new checks go in the structural check, a comment and a test hold that, B-115 closes, and there are no locked edits.
**Unblocked:** T2
**Why it matters now:** T2 rewrites this guard. One option needs your locked edits before the night.
**Context:** (scratch copies of 53c49a9, 2026-12-24)
- Past the limit the guard refuses only on `=`, `++`, `--`, or a `{` then `,` or `..`. A rule added to the u2/u2t loop needs a matching check there (`lib/verify/config.sh:271`). That took three fix rounds in 0.8.0.
- The four hole fixes don't need that loop. Prototyped on the line itself (s and t), they pass all 15 locked guard files.
- In a fuzz of lines nested past the limit, today's guard let 46 of 485 key-setting lines run, all through those same holes. The prototype let 0 of 490 run, with the past-depth code unchanged.
- Refusing every line that hits the limit breaks 182 checks in five locked files, not B-115's 84 in three.

**Options:**
  A. Leave the past-depth code alone. No rule is added to the loop; a comment and a test hold that, and B-115 closes. No locked edits.
  B. The structural rule: hitting the limit after a key refuses. Deletes two helpers, but you edit five locked test files first.
  C. Patch the fallback again, one check per new rule: the approach that took three rounds.

**Recommendation:** A, because it removes the need for matching checks without touching the risky code. It departs from the roadmap's 0.9.1 line, which expected B. Confidence: medium.
  What would change it: a line past the limit that sets a key and runs.
  If it turns out wrong: the review or T2's generator finds that line; B is then a small code change plus your edits.
**Timeline impact:** A: none. B: about an hour of your time, and likely one more review round (a guess). C: one to three more rounds.

### D-2: Do B-272's two pushes move to v0.10.0, or does a narrowed one ship in 0.9.1?            [blocks: plan]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-24 by spec · **Decided:** 2026-12-24
**Answer (user):** A. Move B-272 whole to v0.10.0, where new notification kinds are allowed.
**Unblocked:** nothing else
**Why it matters now:** as designed, B-272 doesn't fit a patch, so the plan needs to know whether it's in.
**Context:**
- Both pushes need new kinds. The notifier has four fixed kinds and texts (`lib/notify.sh:53-64`), and ADAPTER.md documents them as the contract. "Your turn" and "Test edit needs your OK" are neither.
- The design (`~/kits/INBOX.md`, item 14) sends "Your turn" only when Claude's last message has a `needs input:` line or steps. The Stop hook would have to start reading that message.
- A kit with `NOTIFY_ACTIONS` on would get the new pushes without choosing them. A separate switch would be a new key.
- Each push changes a gate or a guard: +1 review each. The send can take over 20 s, and the test guard blocks on a timeout.

**Options:**
  A. Move B-272 whole to v0.10.0, where new kinds are allowed.
  B. Narrow: 0.9.1 ships only the test guard's push, reusing `approval` ("Approval needed"). It shares that kind's 30-minute limit, so it can hide a real approval push. The Stop push moves to v0.10.0.
  C. Both now, reusing `approval` and `input`, with the same limit problem twice.

**Recommendation:** A, because by your R2 rule a new kind isn't a patch, and the reused kinds say less and can drop real pushes. Confidence: high.
  What would change it: missing blocked test edits often enough to accept the vaguer text.
  If it turns out wrong: you miss these two pushes until 0.10.0, as today; retargeting the entry undoes it.
**Timeline impact:** A: none for 0.9.1, one more task in v0.10.0. B: one task and a review, perhaps 1 to 2 hours (a guess). C: about twice B.

### D-3: Is 0.9.1 planned as one night or two, and with which target date?            [blocks: plan, milestones]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-24 by spec · **Decided:** 2026-12-24
**Answer (user):** A. Two nights: the guard and B-274 on 2026-12-25, the release on 2026-12-26. Target 2026-12-27.
**Unblocked:** plan, milestones
**Why it matters now:** it decides whether the release tasks run the same night as the guard, and v0.10.0's plan starts after it.
**Context:** (estimates from past runs, with D-1 A and D-2 A)
- Guard and its reviews: about 5 to 7 hours. S7 took 6.5 hours for four M tasks and four review rounds; S8 about 6 hours for seven tasks and two rounds (core-0-9-0 journal). 0.8.0's guard spec needed five rounds.
- Release: about 2 to 5 hours. 0.8.3's took 1.8 hours, review and release-check included. 0.9.0's first three tasks took 4.2 hours, before its review and release-check, but it held eight specs.
- Together 7 to 12 hours, against the last campaign's 10-hour night.
- Repo D-11 allowed one or two nights.

**Options:**
  A. Two nights: guard and B-274 on 2026-12-25, release on 2026-12-26. Target 2026-12-27.
  B. One night, 2026-12-25, target 2026-12-26. If the guard needs a third review round, the release is parked for the day.
  C. Two nights, with no target date.

**Recommendation:** A, because guard work has needed two to five review rounds, and the day between lets release-check run on the base first, as AGENTS.md asks. Confidence: medium.
  What would change it: the guard's review approving by round 2; the release can then run by day on 2026-12-26.
  If it turns out wrong: night 2 is short, and at most a day is lost.
**Timeline impact:** A: v0.10.0 can start about 2026-12-27, within D-11's 2 to 3 days. B: a day earlier if it holds. C: as A, undated.

### D-4: Does T2 also close two neighbours of B-120 and B-121 that R2 and R3 don't name?            [blocks: T2]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-24 by planner · **Decided:** 2026-12-24
**Answer (user):** A. Close both in T2.
**Unblocked:** T2
**Why it matters now:** T2's review will find them on night 1. While this is open, `hawthorne init` parks T2.
**Context:** (the planner's probes on 0.9.0's guard, 2026-12-24; in each, the guard runs the line and the step sees the key)
- Other empty expansions between `++` or `--` and a key: `((++${e}PROTECTED_TESTS))`, also `$@` and `$(:)`. R2 covers only `$0` to `$9`.
- A subscript with no name before it: `a=([PROTECTED_TESTS $OP 5]=1)`, with `OP==` in the config. R3 says `name[`.
- Both fixes fit in the structural check and the arithmetic test, about three lines. On a scratch sketch they refuse these lines, R9's controls still run, and all 15 locked guard files pass.

**Options:**
  A. Add both to T2, with tests. New false refusals, rare: a line with arithmetic, then `++` or `--` before an expansion, then a key; and `]=` on a line with a key, a blank and an expansion.
  B. Leave them out: a Known limit in 0.9.1 and one backlog entry.
  (C. defer — B, recorded as the default)

**Recommendation:** A, because they set the same keys by the same openings, and a later release would need its own guard review. Confidence: medium.
  What would change it: a real step that needs one of those false refusals.
  If it turns out wrong: a repo's harmless line exits 2 and moves to a script file; undoing it is a few lines.
**Timeline impact:** A: perhaps 20 minutes on night 1 (a guess). B: none.

### D-5: Does 0.9.1 also fix the lead's result schema that the installed CLI refuses (B-287)?            [blocks: T3, T6]  [reversible: yes]
**Status:** superseded · **Raised:** 2026-12-25 by lead · **Decided:** 2026-12-25 · **Superseded:** 2026-12-25 by D-6
**Answer (user):** A. Add it to 0.9.1.
**Unblocked:** T3, T6
**Why it matters now:** without the fix, 0.9.1 ships with a Hawthorne that loses every lead session at launch on the installed CLI. Night 2 runs on the installed 0.9.0, so it needs the wrapper on PATH whichever option is taken.
**Context:**
- CLI 2.1.358 refuses the `$schema` line, line 2 of `lib/hawthorne/lead-result.schema.json` (night 1's `.agent/hawthorne/stream-20261225T051256Z.err`).
- `lib/hawthorne/session.sh:387` passes that file whenever the CLI's help lists the flag.
- `tests/test-hawthorne-lead-result.sh` compares the argument with the file itself, so no locked edit is expected (read, not run).
- No 0.9.1 requirement or task covers it, and requirements.md lists `lib/hawthorne/` under "Must not change".

**Options:**
  A. Add it to 0.9.1: drop the line, with a requirement, a small task and a new test.
  B. Leave it for v0.10.0: every run on 0.9.1 needs the wrapper too, which broke four tests on night 1.
  (C. defer — same as B)

**Recommendation:** A, because it is one line and 0.9.1 is a fixes-only patch. Confidence: high.
  What would change it: the CLI still refusing the schema without that line.
  If it turns out wrong: the first launch on 0.9.1 fails within a minute, and undoing it is a one-line revert.
**Timeline impact:** A: one small task before T3. B: none.

### D-6: Does 0.9.1 also fix the lead's result schema that the installed CLI refuses (B-287)?            [blocks: T3, T6]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-25 by lead · **Supersedes:** D-5 · **Decided:** 2026-12-25
**Answer (user):** A. Add it to 0.9.1, with the locked edit, which the user made (f030ca4).
**Unblocked:** T3, T6
**Why it matters now:** without the fix, 0.9.1 ships with a Hawthorne that loses every lead session at launch on the installed CLI. Night 2 runs on the installed 0.9.0, so it needs the wrapper on PATH whichever option is taken.
**Context:**
- CLI 2.1.358 refuses the `$schema` line, line 2 of `lib/hawthorne/lead-result.schema.json` (night 1's `.agent/hawthorne/stream-20261225T051256Z.err`).
- `lib/hawthorne/session.sh:387` passes that file whenever the CLI's help lists the flag.
- Corrects D-5, which expected no locked edit: `tests/test-hawthorne-lead-result.sh:248` demanded the `$schema` line, and 6 of its 697 checks fail without it. The user made that edit on 2026-12-25 (f030ca4), after the CLI took the schema without the line.
- No 0.9.1 requirement or task covers it, and requirements.md lists `lib/hawthorne/` under "Must not change".

**Options:**
  A. Add it to 0.9.1: drop the line, with a requirement, a small task, a new test and the user's one-line locked edit.
  B. Leave it for v0.10.0: every run on 0.9.1 needs the wrapper too, which broke four tests on night 1.
  (C. defer — same as B)

**Recommendation:** A, because it is one line and 0.9.1 is a fixes-only patch. Confidence: high.
  What would change it: a CLI that needs the line; 2.1.358 takes the schema without it.
  If it turns out wrong: the first launch on 0.9.1 fails within a minute, and undoing it is a one-line revert.
**Timeline impact:** A: one small task before T3. B: none.

### D-7: Does 0.9.1 get one more guard round for review r6's two spellings, or ship them as documented limits?            [blocks: T3]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-25 by lead · **Decided:** 2026-12-25
**Answer (user):** A. One last round, then a cutoff: later spellings that 0.9.0 also lets through are documented and filed, not fixed. A loosening still blocks.
**Unblocked:** T3
**Why it matters now:** `ship/core-0-9-1-fixes` can't be approved as it is, because ADAPTER.md says both forms are caught.
**Context:**
- r6 (`.agent/review/ship/core-0-9-1-fixes.md`): `$e"declare" zz=" "* -i y`, and `"declare" ";"* -i y`, still hide a later `-i`, on 0.9.0 too. Nothing 0.9.0 refuses now runs.
- It is the sixth review of this guard, and each found more spellings. plan.md, T2, "What must be fixed", covers these two.
- The reviewer's trial fix refuses all 15 repro lines at no extra cost; the committed guard tests weren't run on it.
- B-281 is the stricter approach that would end the series.

**Options:**
  A. One last round, then a cutoff: fix both and review again. After that, a new spelling that 0.9.0 also lets through is documented and filed, not fixed. Anything 0.9.0 refuses that now runs still blocks.
  B. No more fixes: relax the requirement, and correct ADAPTER.md and the guard's comment. It still needs a verify and a short review.
  (C. defer — the branch and T3 wait)

**Recommendation:** A, because the fix is small and sketched, and B saves little time. Confidence: medium.
  What would change it: the fix failing a committed guard test.
  If it turns out wrong: about an hour is lost, and B is still open.
**Timeline impact:** A: roughly 1 to 1.5 hours on 2026-12-25. B: a little less.
