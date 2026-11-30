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
