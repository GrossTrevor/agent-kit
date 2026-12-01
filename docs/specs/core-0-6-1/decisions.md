# Decisions — core-0-6-1

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-6-1`.

### D-1: May you edit two lines of the locked tests/test-kit-info.sh so template conditions can stack (K-2)?            [blocks: T11, T12]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-30 by lead · **Decided:** 2026-11-30
**Answer (user):** A. Yes, apply the patch (docs/proposals/core-0-6-1-K-2-locked-edit.patch) to tests/test-kit-info.sh before the run: K-2 ships in 0.6.1, the three ship lines are gated, and the AGENTS.md lesson goes.
**Unblocked:** T11, T12
**Why it matters now:** K-2 changes what a stacked `{{?A}}{{!B}}` line renders, and a locked test pins the old reading.
Without your edit, T12 can't pass `tests/run.sh`.
**Context:**
- `tests/test-kit-info.sh:202-210` renders `{{?NOTIFY_CMD}}{{!NOTIFY_CMD}}…` and expects the line printed with its
  second marker as text. After K-2, that line is dropped.
- Patch: `docs/proposals/core-0-6-1-K-2-locked-edit.patch`. It rewords the template line and the label, and drops one
  expected line. It applies to main and is shellcheck clean.
- The follow-up was filed for 0.6.1 at core-0-4-0's close (`docs/proposals/core-0-4-0-followups.md` item 2). Three
  ship lines are wrong in in-place workspaces until it lands.
**Options:**
  A. Apply the patch before the run: K-2 ships, the ship lines are gated, and the AGENTS.md lesson goes.
  B. Drop K-2 from 0.6.1: the lesson stays, and the three ship lines stay wrong for in-place workspaces.
  C. Defer: the run parks T11 and T12, and the rest ships.
**Recommendation:** A. Confidence: high.
  What would change it: another locked test pinning the one-prefix reading (none found).
  If it turns out wrong: `tests/run.sh` fails on T12's branch, and you'd revert the patch.
**Timeline impact:** A: none. B and C: K-2 moves to 0.6.2.

### D-2: Should enable say when core.hooksPath shadows an existing .git/hooks/pre-commit (K-7)?            [blocks: T9, T10]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-30 by lead · **Decided:** 2026-11-30
**Answer (user):** A. An enable note plus the user's one-line edit (docs/proposals/core-0-6-1-K-7-locked-edit.patch): enable names the shadowed hook, and nothing else changes. Chosen after a check: the patch passes tests/test-enable-personal.sh 176/176 against a simulated note, and Codex's second opinion also picked A.
**Unblocked:** T9, T10
**Why it matters now:** with the default `ENABLE_PRECOMMIT=hookspath`, enable sets `core.hooksPath`, and an existing
`.git/hooks/pre-commit` then stops running without a word (0.6.0 known limit, `CHANGELOG.md:165-166`).
**Context:**
- The fix point is `tools/kit-enable.sh:257-258`. Enable already prints notes there (`notes+=`, `:260`).
- core-enable-personal R5 says hookspath is "as in 0.5.0". The locked `tests/test-enable-personal.sh:708` pins the
  workspace default report to 0.5.0's, and that case has such a hook.
- Patch: `docs/proposals/core-0-6-1-K-7-locked-edit.patch`, one line comparing the report without the note.
- A health WARN instead would break three or more locked assertions (`tests/test-kit-health-precommit.sh:994`,
  `:1015`, `:1017`).
**Options:**
  A. An enable note plus your one-line edit: enable names the hook, and nothing else changes.
  B. Leave it a known limit: no locked edit, and the hook keeps going quiet.
  C. A health WARN: it's seen on every health run, but needs a larger locked edit.
**Recommendation:** A. Confidence: medium.
  What would change it: wanting the warning after enable too (C).
  If it turns out wrong: a note is cheap to turn into a WARN in 0.6.2.
**Timeline impact:** none for A or B. C adds about an hour, plus your edit.

### D-3: When hawthorne init finds a done task whose branch isn't merged, should it refuse or rerun the task (FB-3)?            [blocks: T5, T6]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-30 by lead · **Decided:** 2026-11-30
**Answer (user):** A. Refuse: init names the spec, task and branch, and offers "merge it" or `--from <slug>=<branch>`. Nothing runs on a wrong base.
**Unblocked:** T5, T6
**Why it matters now:** today init drops the task as done (`lib/hawthorne/run.sh:389-395`), so a dependent task starts
on a ship branch without its code.
**Context:**
- The case: T1 was done and merged into an older stage's ship branch that isn't in the base. A new run with a new ship
  and no `--from` drops T1, and T2 becomes ready at once (INBOX-2, found along the way).
- Init runs at `/hawthorne prep`, while you're there (`skills/hawthorne/SKILL.md`).
- A done task with no recorded branch, or a deleted one, stays "merged", as today.
**Options:**
  A. Refuse: name the spec, task and branch, and offer "merge it" or `--from <slug>=<branch>`. Nothing runs on a wrong
     base.
  B. Keep it pending: the run redoes T1 on the new ship. It never blocks prep, but costs a task's work and can
     conflict with the old branch.
  C. Defer: the spec takes A.
**Recommendation:** A. Confidence: high.
  What would change it: init running unattended, where a refusal would stall a night.
  If it turns out wrong: prep shows the refusal at once, and switching to B is a few lines.
**Timeline impact:** none.

### D-4: When the hooks path comes from the global or system git config and the hook lacks any companion line, should health's FAIL step print the guarded line instead of R6's?            [blocks: none (T8 follow-up)]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-01 by overstreet · **Decided:** 2026-12-01
**Answer (user):** A, by the user during /overstreet core-0-6-1 (review round 1). Health's fix-up step prints the guarded line for a global or system hooks path, as enable does; shipped in feat(T10) review r1 and r2.
**Unblocked:** none (T8 follow-up)
**Why it matters now:** a user who follows health's step instead of enable's would put R6's line in a global hook. Every repo without the kit would then refuse to commit, which is the bug K-4 fixes.
**Context:** R11 says only that enable prints the guarded line and health accepts it (requirements.md R11). The locked `tests/test-kit-health-precommit.sh` header (lines 4-7) says health prints "the same text enable printed". plan.md T8 limits `bin/kit-info` to `:413` and the K-5 lines. Raised by T8's test-writer; its tests assert neither way.
**Options:**
  A. Health's step uses the guarded line for global or system scope: consistent with enable; about 10 more lines in `bin/kit-info`, beyond T8's scope, plus a new test file.
  B. Leave it: health keeps R6's line for that scope, named in the release notes as a known limit.
  (C. defer: B, which is what core-0-6-1 ships.)
**Recommendation:** A, because health and enable printing different lines for one hook is the confusion K-4 removes. Confidence: medium. What would change it: no global-scope user ever reading health's steps. If it turns out wrong: a one-line follow-up and a new test.
**Timeline impact:** A: about 10 lines in a follow-up task, no milestone moves. B: none.


### D-5: How should core-0-6-1 handle the run guard after review round 3?            [blocks: verifier, hand-off]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-01 by overstreet · **Decided:** 2026-12-01
**Answer (user):** A, by the user during /overstreet core-0-6-1 (after review round 3). Round 4 (feat(T2) review r3) was made; its review found another fail-open regression, which led to D-6.
**Unblocked:** nothing else
**Why it matters now:** the branch can't ship with fail-open regressions against main, and each guard fix round so far fixed its findings while opening new holes.
**Context:** the round-3 review (.agent/review/ship/core-0-6-1-r3.md) has 3 regressions vs main (chained cd from the lead's cwd lands a merge on main; a cwd in an unrelated repo becomes "the run"; the raw long-line pattern misses a backtick) and 3 low non-regressions. All 3 regressions come from choosing one directory to check. AGENTS.md budgets one extra round for guard fixes; it is used. T2's tests are locked, so reverting T2 needs the user's edits.
**Options:**
  A. Round 4 with a monotone design: check every candidate (cwd, each cd target, the CLAUDE_PROJECT_DIR run), refuse if any refuses; a cwd counts as a run only if it holds .agent/hawthorne; refuse a non-simple rest with cd/pushd/subshell before a branch-changing git; add the backtick. The 3 non-regressions go to 0.6.2. Then a round-4 review.
  B. Revert T2 entirely (guard as 0.6.0, K-3 to 0.6.2); needs the user's locked edits dropping T2's three test files.
  (C. defer: the branch stays unshipped.)
**Recommendation:** A, because refusing when any check refuses can't allow what the earlier head refused, which removes the cause of all three. Confidence: medium. What would change it: round 4 finds another regression (then B). If it turns out wrong: the round-4 review catches it before hand-off.
**Timeline impact:** A: hand-off moves about 1-2 hours. B: about the same, plus the user's edits; K-3 slips to 0.6.2.


### D-6: Round 4 found another fail-open regression in the run guard. Revert T2 or fix once more?            [blocks: verifier, hand-off]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-01 by overstreet · **Decided:** 2026-12-01
**Answer (user):** B, by the user during /overstreet core-0-6-1 (after review round 4). T2 reverted (516852a): the run guard, gate and policy.sh are 0.6.0's. The user removed T2's four locked test files (87e9762). K-3 moves to 0.6.2.
**Unblocked:** verifier, hand-off
**Why it matters now:** the branch can't ship with a guard that allows what main refuses, and every guard fix round so far opened a new hole.
**Context:** .agent/review/ship/core-0-6-1-r4.md: hw_mask blanks quoted text the shell runs (multi-line commands with an apostrophe in a comment, `bash <<<`, `echo '...' | sh`, `bash -c -- '...'`), so a `git -C R merge` inside it lands on main; the candidate cap's `break` allows past 65 repeats; two false refusals. D-5 A's brief named another round-4 regression as the condition for B. Reverting T2 needs the user's locked edit removing T2's four test files; nothing else on the branch depends on T2.
**Options:**
  A. Round 5, additive only (raw-line -C/--git-dir candidates, dedupe, refuse past the cap), then a round-5 review.
  B. Revert T2: policy.sh and both hooks back to main's exactly; K-3 to 0.6.2; the user removes the four locked test files.
  (C. defer: the branch stays unshipped.)
**Recommendation:** B, D-5's stated flip condition; after four rounds the new parsing is the risk, and B has zero regression risk. Confidence: medium. What would change it: K-3 needed in 0.6.1 (then A). If it turns out wrong: K-3 waits a release; nothing breaks.
**Timeline impact:** A: about 1-2 hours plus another review. B: about 30 minutes plus the user's step; K-3 slips to 0.6.2.


### D-7: May you narrow one line of the locked tests/test-pipeline-ship-handoff.sh so the ship skill can use stacked conditions (K-2b)?            [blocks: T12 merge green, review, verify]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-01 by overstreet · **Decided:** 2026-12-01
**Answer (user):** A, by the user during /overstreet core-0-6-1. The user's locked edit K-2b (c2167f8) narrowed tests/test-pipeline-ship-handoff.sh:172 to stacks on a HANDOFF_TEMPLATE line.
**Unblocked:** T12 merge green, review, verify
**Why it matters now:** design §2 (R5) puts `{{?WORKSPACE}}{{!AGENT_IN_PLACE}}` on the ship skill's lines 10, 87, 173, but the locked `tests/test-pipeline-ship-handoff.sh:172` refuses any ship-skill line that starts with two prefixes. The ship branch can't go green, and the review can't start, until one of them changes.
**Context:** the assertion's title says "stacks no condition on a HANDOFF_TEMPLATE line (one marker counts)", but its regex `^\{\{[?!][A-Z_]+\}\}\{\{[?!]` matches any key. It was written before D-1 let conditions stack. Design §2 checked `tests/test-pipeline-ship.sh:247-256` and missed this file. T12 (83c2ff8, merged as 560ea62) passes its own 275 tests and the K-2 case; this is the one failure. Patch: `docs/proposals/core-0-6-1-K-2b-locked-edit.patch` narrows the regex to stacks that include HANDOFF_TEMPLATE (probed: 0 matches on T12's skill; still catches HANDOFF_TEMPLATE stacked before, after or between other prefixes).
**Options:**
  A. Apply the patch (your locked edit, like K-2, K-5, K-7): T12 ships as designed. One line; no code change.
  B. Drop R5 from 0.6.1: revert T12's ship-skill lines, keep cmd_render stacking. The new locked test-kit-info-render-stack.sh pins R5, so it would also need your edit; R5 moves to 0.6.2.
  (C. defer: the branch stays red; review and verify wait.)
**Recommendation:** A, because the test's own title says it guards HANDOFF_TEMPLATE only, and the patch keeps that guard. Confidence: high. What would change it: a reason HANDOFF_TEMPLATE-free lines must never stack. If it turns out wrong: a new test file restores the wider check.
**Timeline impact:** A: none beyond your step. B: R5 slips to 0.6.2, plus a second locked edit.
