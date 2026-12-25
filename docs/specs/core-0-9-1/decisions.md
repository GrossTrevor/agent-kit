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
