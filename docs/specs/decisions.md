# Decisions — repo

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide repo`.

### D-1: Should `moab prep` pass `--from` between specs in the same stage, so the script, not the lead, stacks them?   [blocks: nothing in core-workflow; after the campaign]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-18 by moab-checkin · **Decided:** 2026-11-23
**Answer (user):** Option A: a stage bullet `- Stack: <slug> on <slug>` in campaign.md; `moab prep` turns it into `--from <slug>=<the other spec's ship branch>`, and lint checks both slugs are covered by the stage.
**Unblocked:** nothing, in, core-workflow;, after, the, campaign
**Why it matters now:** three stages (S1, S2e, S3a) put two specs that share files in one night, and each time the run cut both ship branches from the base. The lead had to stack them by hand, from a journal note; if a lead misses it, the second spec's tasks park.
**Context:**
- `lib/moab/stage.sh:128-142` adds `--from` only when the whole stage stacks on an unmerged earlier stage.
- `hawthorne init` already takes `--from <slug>=<branch>`, and a branch that doesn't exist yet at init is fine: the lead cuts it at the spec's first task (`lib/hawthorne/run.sh:353`).
- Journal 2026-11-15T00:39 (S1), 2026-11-17T09:56 (S2e); core-workflow D-29 (S3a).
**Options:**
  A. A stage bullet `- Stack: <slug> on <slug>` in campaign.md; `moab prep` turns it into `--from <slug>=<the other spec's ship branch>`, and lint checks both slugs are covered.
  B. Infer it: when two covered specs' plans name each other's ids, stack the later one on the earlier.
  C. Defer: leads keep stacking from journal notes.
**Recommendation:** A, because it is explicit, lintable and small. Confidence: medium.
  What would change it: a plan format that already records cross-spec deps in a parseable way; then B. If it turns out wrong: one bullet and a few lines in stage.sh to remove.
**Timeline impact:** none for the campaign; about one task after it.

### D-2: Should 0.3.1 narrow the core `ts-eval` semgrep rule for the `new Function(this, $ID, {...})` construct (core-0.4.0 plan C-25, F-7)?   [blocks: core 0.3.1]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-23 by claude · **Decided:** 2026-11-23
**Answer (user):** Option A: narrow `ts-eval` in 0.3.1 with one `pattern-not` for `new Function(this, $ID, {...})` (the AWS CDK `lambda.Function` construct), plus a test that `new Function('a','return a')` still fires.
**Unblocked:** core, 0.3.1
**Why it matters now:** C-25 is in 0.3.1, the next release. It narrows a core scanner rule, and the rules say never to loosen a scanner rule without the user.
**Context:**
- `lib/stacks/js/rules.yml:13-20`: `ts-eval` matches every `new Function(...)`.
- The plan (VER-121) adds one `pattern-not`: first argument `this`, an object literal last. The work kit's own copy of the rules already carries it.
- A new test would keep `new Function('a','return a')` flagged.
**Options:**
  A. Take it in 0.3.1, as narrow as planned, with the test that the string form still fires. S.
  B. Leave the core rule alone. The kit keeps its rules copy, or uses a `nosemgrep` comment at the one call site.
  C. Defer to 0.4.0.
**Recommendation:** A. The pattern is narrow, it's a real false positive, and the still-fires test pins the case that matters. Confidence: medium.
  What would change it: if the construct shows up in only one file of one repo, the inline exemption (B) is smaller.
  If it turns out wrong: a dynamic-code bug in the construct goes unflagged. Undo by deleting one `pattern-not`.
**Timeline impact:** none under any option.

### D-3: Should a Hawthorne run fold its own `fixup!` commits overnight (core-0.4.0 plan C-9)?   [blocks: 0.4.0 piece f; the work kit's D-9 switch]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-23 by claude · **Decided:** 2026-11-23
**Answer (user):** Option A: the run's lead folds `fixup!` commits overnight with a core `hawthorne fold` verb, opt-in by key (`RUN_FOLD_FIXUPS`), with the plan's checks plus the four additions: raw rebase refused in runs; refuse if another local ref holds a commit being rewritten; record each ship branch's start; `rebase -i` with a no-op sequence editor. One more review round before the merge.
**Unblocked:** 0.4.0, piece, f;, work, kit's, D-9, switch
**Why it matters now:** this is the plan's only loosening of a run rule. Piece f can't be specced without an answer.
**Context:**
- Read in the code: raw `git rebase` is refused only on the base (`policy.sh:139-150`). `--amend` and `core.hooksPath` are refused everywhere (`policy.sh:43-44`). So "raw rebase stays refused" would be new.
- A run records `base_sha` (`run.sh:321`), not where each `<prefix><slug>` started.
- Local git is 2.43. Non-interactive `--autosquash` needs 2.44.
- A rebase doesn't run `pre-commit`. The identical-tree check is what makes the fold safe.
**Options:**
  A. As the plan has it (opt-in, lead-run `hawthorne fold`), plus: refuse raw rebase in runs; refuse if another local ref holds a commit being rewritten; record each branch's start; `rebase -i` with a no-op editor. L, with one more review round.
  B. The same verb and checks, run by the user as a morning step. M. Adds a step every morning.
  C. Defer; the kit keeps its hawthorne.
**Recommendation:** A with those four additions. An identical tree means the fold changes no code, and the recorded sha undoes it. B makes mornings harder (goal 1). Confidence: medium.
  What would change it: if v5 D-1 needs only the fix loop overnight, take B.
  If it turns out wrong: the report shows a mismatch; reset to the pre-fold sha.
**Timeline impact:** A: piece f goes from M to L. B: less. C: the D-9 switch slips.
