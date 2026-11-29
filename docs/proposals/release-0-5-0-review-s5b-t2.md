fix-needed

# release-0-5-0 T2 review (S5b, docs only), with the Codex second opinion

Branch `ship/core-0-4-0-s5b-release-0-5-0` at `d5b26c0`. Scope: `959fa41 feat(T2)`, which adds `VERSION` 0.5.0,
CHANGELOG.md's `## 0.5.0 (2026-11-29)` and MIGRATION.md's `## 0.4.0 to 0.5.0`. I read it against plan.md `### T2`
and Needs attention, requirements.md R1-R7, R11 and R12, and both release-notes.md files, and checked each behaviour
claim against the code.

**Verdict: fix-needed.** Two claims mislead a kit (findings 1 and 2), and five more are missing or loosely worded. All
of them are docs-only fixes to `CHANGELOG.md` and `MIGRATION.md`, so they go in before T3 builds the tarball (plan.md
Needs attention 2). Nothing here needs a user decision.

Not run, as the lead asked: `agent-verify` (including `diff`, so there is no change report) and `tests/run.sh`, because
a full run is in progress. The diff touches only `VERSION`, `CHANGELOG.md` and `MIGRATION.md`, the files T2 owns. T2's
own verify (`agent-verify full`) belongs to the lead and is in that run.

Repros sit beside the review file in `.agent/review/ship/core-0-4-0-s5b-release-0-5-0/`. Each runs as
`bash <path>`, under tests/lib.sh's scratch `$WORK`, and is read-only on the repo.

## What holds

- **R1:** VERSION is `0.5.0`.
- **R2:** the first `## ` heading is `## 0.5.0 (2026-11-29)`. That matches the commit's UTC date (13:45 +0000), and
  there is no `## Unreleased`.
- **R4:** the opening paragraph names all 5 keys, `kit_isolation`, the 3 commands and the `[ask: <who>]` tag. It says
  C-19's floor is the exception and links MIGRATION.md.
- **R6:** `git diff 47e2c77 HEAD -- lib/adapter.sh` adds exactly the 5 `KA_KEYS` (`HANDOFF_TEMPLATE`, `AGENT_ISOLATION`,
  `SPECS_TRACKED`, `USER_LABEL`, `CHECK_WORKSPACE_REPOS`) and `KA_FUNCTIONS+=(kit_isolation)`. Every one is in
  MIGRATION's section, with defaults that match the adapter (`worktree`, `yes`, empty, `user`, `off`).
- **R3:** every release-notes bullet from both specs is in the entry with its behaviour kept, apart from findings 2, 9
  and 10 below.
  - The pipeline-places bullets are verbatim.
  - All 6 of pipeline-places' Known limits and all 19 of status-people's are in the merged block.
  - C-19 is named as a tightening for every kit, with no key to turn it off (D-1 A).
- **Tests line:**
  - `git diff --diff-filter=A --name-only 47e2c77..HEAD -- tests/` lists 21 test files, 4 fixtures and
    `tests/mocks/web/kit/handoff.txt`. The entry names all of them.
  - `--diff-filter=M` lists only the 3 locked tests, each adding the same `ADDED_050` five names (D-2 A), plus
    additions to the two `.tsv` fixtures and the mock adapters. So "Status and people made no locked-test edit" holds.
- **R5:** MIGRATION's section is lists only (no `|` rows), in release-0-4-0's shape. The sync step matches
  `tools/sync-core.sh`'s usage (`<tarball> --into <core dir>`, `.sha256` beside it), as in the 0.3.2-to-0.4.0 step.
- **R7:** a case-insensitive scan of the added lines found nothing. It checked for kit, person, host, cloud and account
  names, URLs, loopback addresses and twelve-digit runs, using a pattern file because the run guard refuses those words
  on a command line. `USER_LABEL`'s example is `demo-user`.
- **Other claims checked against the code, and they hold:**
  - `USER_LABEL`'s and `CHECK_WORKSPACE_REPOS`'s health FAILs (`bin/kit-info:369-370`).
  - `get D-<n> answered by <who>` (`lib/status/render.jq:40,49,70`, `view.jq:121`).
  - Floor refusals exit 3 (`lib/hawthorne/run.sh:718-731`).
  - `Confidence:` is now matched in any case. 0.4.0's lint, `git show 47e2c77:lib/status/decisions.sh`, was
    case-sensitive.
  - The four derived render names (`bin/kit-info:589`).

## Findings

- [confirmed] **wrong, medium.** MIGRATION.md:342-343, "append each line it prints to the repo's `.git/info/exclude`".
  - **The problem:** `kit-info specs-ignored` prints `<repo><TAB><exclude line>` (`bin/kit-info:579`; ADAPTER.md:258-259
    says so). A kit that follows the step literally appends the repo path and the tab as well, and the specs stay
    visible.
  - **Repro:** `repro-migration-exclude.sh` prints `REPRO literal: CONFIRMED`: after the literal step it still exits 1,
    and git shows `?? docs/specs/demo/requirements.md`. Appending only the part after the tab gives exit 0 (`CONTROL
    field2: ok`).
  - **Fix:** replace the bullet with "- Personal specs: set `SPECS_TRACKED=no`, then run `kit-info specs-ignored`. Each
    line it prints is a repo, a tab, and an exclude line: append the part after the tab to that repo's
    `.git/info/exclude` (every line, one per link on the way). A `?` there means check that repo by hand. `hawthorne
    init` prints the same step ready to run."
  - **Source:** claude (codex found it too).
- [confirmed] **wrong, low.** CHANGELOG.md:74, "Pipeline places, open before the S5 guard round's fixes (…)".
  - **The problem:** this reads as if the S5 guard round fixed these. It made no fixes: D-11 A ships all four as 0.5.0
    known limits, and `lib/common.sh` hasn't changed since T11 (`d32c79e`).
  - **Repro:** `.agent/tmp/review-s5-t11/repro-specs-walk.sh`, re-run on HEAD, still prints `REPRO CH1`, `CH2`, `NL` and
    `FILE: CONFIRMED`.
  - **Fix:** "- Pipeline places, from the S5 guard review of T11 (docs/proposals/core-pipeline-places-review-s5-t11.md,
    D-11 A), still open in 0.5.0: a chain of links …"
  - **Source:** claude.
- [confirmed] **wrong, low.** CHANGELOG.md:39 and MIGRATION.md:351, "a refusal exits 3 and changes nothing".
  - **The problem:** `hawthorne decide` files the brief (`lib/hawthorne/run.sh:722`) before it checks the logged entry
    (`:725-731`). A heading with a tag before its colon (`### D-?  [reversible: yes]: Which …? [blocks: T1]`) passes
    lint and the brief-file checks. `kit-status decision add` then rewrites the heading to `### D-1: yes]: …`
    (`lib/status/decisions.sh:113`, the `[^:]*` in the heading `sub`, the same since 0.4.0).
  - **Repro:** `repro-floor-changes-log.sh` prints `REPRO: CONFIRMED`: decide exits 3, and decisions.md has gained an
    open D-1. The 100 KB known limit already admits a filed entry.
  - **Fix (both files):** "a refusal exits 3 and records no answer; a brief it had to file first stays in the log as an
    open entry".
  - **Follow-up for the lead (code, not T2):** the heading rewrite drops the text before the first colon. That is a
    0.4.0 bug, and it fails closed here.
  - **Source:** codex, confirmed by claude.
- [confirmed] **missing, low.** CHANGELOG.md:46-47 and MIGRATION.md:328-329 (`CHECK_WORKSPACE_REPOS`).
  - **The problem:** with `on`, a spec that has `plan.md` but no status file becomes a MISMATCH and `--check` exits 1,
    where 0.4.0 gave a note. This applies in a single repo too (`lib/status/check.sh:220-221`; core-status-people plan.md
    R8).
  - **Evidence:** `tests/test-status-check-workspace.sh:214,309` pins it.
  - **Fix:** add "With `on`, a spec with `plan.md` and no status file is a MISMATCH (`--check` exits 1) instead of a
    note, in a single repo too."
  - **Source:** codex.
- [confirmed] **missing, low.** MIGRATION.md:355-356 names only two of the new health FAILs.
  - **The problem:** `kit-info health` also FAILs these (`bin/kit-info:367-374,545-558`):
    - `AGENT_ISOLATION` outside `worktree`/`none`/`caller`;
    - `caller` with no `kit_isolation`, or one that fails at the kit root;
    - `SPECS_TRACKED` outside `yes`/`no`;
    - a `HANDOFF_TEMPLATE` file that is missing or unreadable.
  - **Repro:** `repro-health-new-keys.sh` prints a FAIL for each.
  - **Fix:** "- `kit-info health` FAILs a value outside each new key's list (`AGENT_ISOLATION`: worktree, none or caller;
    `SPECS_TRACKED`: yes or no; `CHECK_WORKSPACE_REPOS`: off or on; `USER_LABEL` outside
    `^[A-Za-z][A-Za-z0-9._-]{0,31}$`), `caller` with no working `kit_isolation`, and a `HANDOFF_TEMPLATE` it can't read."
  - **Source:** claude.
- [confirmed] **missing, low.** MIGRATION.md:342-343 (personal specs) and CHANGELOG.md:18-20.
  - **The problem:** under `SPECS_TRACKED=no`, `hawthorne preflight` FAILs and `hawthorne init` stops while git can see
    the specs, and init prints the append step (`lib/hawthorne/run.sh:192-202,341-352`).
  - **Fix:** in MIGRATION's personal-specs bullet (with finding 1's text), add "Until then `hawthorne preflight` FAILs
    and `hawthorne init` stops."
  - **Source:** codex.
- [confirmed] **wording, low.** MIGRATION.md:332-333 (and the same row at :142-143), `kit_isolation`.
  - **The problem:** "prints `worktree` or `none` … Exit 3 means `worktree`; anything else means `none`" leaves out
    exit 0 as the condition, and leaves out health.
  - **Evidence:** `bin/kit-info:514-558`, ADAPTER.md:478.
  - **Fix:** "Exit 0 printing `worktree` or `none` is the answer; exit 3 means `worktree`; any other exit or output means
    `none`, with a warning, and `kit-info health` FAILs. Under `caller` with no `kit_isolation`: `worktree`, and health
    FAILs."
  - **Source:** codex and claude.
- [confirmed] **wording, low.** CHANGELOG.md:15, "default `worktree`, which renders every agent and skill as 0.4.0
  does".
  - **The problem:** the decide and hawthorne skills render differently in 0.5.0 under every default
    (`tests/fixtures/render-0.4.0.sha256:8`: "core-status-people T8 changed the decide and hawthorne skills … so those
    four sums are updated").
  - **Fix:** "(C-6; default `worktree`, under which this key changes no render; the decide and hawthorne skills change
    for C-19 below)".
  - **Source:** codex.
- [confirmed] **wording, low.** CHANGELOG.md:67, "the mock kits' adapter files gain the new keys and function".
  - **The problem:** they gain only 3 of the 5 keys (`git diff 47e2c77..HEAD -- tests/mocks`). `HANDOFF_TEMPLATE` and
    `CHECK_WORKSPACE_REPOS` are in no mock `adapter.conf`.
  - **Fix:** "the web mock's adapter.conf gains `SPECS_TRACKED` and `USER_LABEL`, and the workspace mock's gains
    `AGENT_ISOLATION` and `kit_isolation`".
  - **Source:** claude.
- [confirmed] **wording, low.** CHANGELOG.md:104-105 drops two parts of the release-notes bullet.
  - **The problem:** it leaves out `A or OPTION B` (the Option prefix in any case, `lib/hawthorne/run.sh:614`) and "with
    markdown, quotes or spaces around either letter".
  - **Fix:** list "`Option A or Option B`, `A or OPTION B`, `A, B`, `A & C`", then "with markdown, quotes or spaces
    around either letter (`**A** or **B**`)".
  - **Source:** claude.
- [confirmed] **wording, low.** CHANGELOG.md:107-109, "A capital followed by a digit counts as a letter, so `A or B2`
  and `A, C-19 says so` are refused".
  - **The problem:** the C in `C-19` is followed by `-`, not a digit. That brief is refused only when C is one of its
    options.
  - **Repro:** `repro-floor-c19.sh`: with options A and B, `TWO: exit 0` (decided as A); with A, B and C, `THREE: exit
    3`.
  - **Fix:** "A capital followed by a digit counts as a letter, so `A or B2` is refused. `A, C-19 says so` is refused
    too when the brief has a C: the floor can't tell it from a second choice, so it fails closed."
  - **Source:** claude.

## Dropped

- [dropped] codex: "`Confidence:` was already matched in any case on main". The entry compares against 0.4.0, and
  `git show 47e2c77:lib/status/decisions.sh` matches `Confidence:` case-sensitively (`grep -Eq`), so the claim holds.
- [dropped] codex: "`plan B` and `B-tree` are read as B". The sentence presents them as reason text after the leading
  letter (`A because …`), which matches the release notes and `hw_letter`.
- [dropped] codex: "add that all confidence values must agree" (`run.sh:661`). It isn't in the release notes, and it
  only refuses (fails closed), so no kit is misled.
- [dropped] codex: "the session-start line can name the assignee through `next.action`". There is no repro, and the
  limit's text is the release notes'.
- [dropped] codex: `USER_LABEL` detail (fixed labels for deferred and superseded answers; the floor checks under
  `LC_ALL=C`). Nothing in it contradicts the entry. The C-locale check only makes the floor stricter.
- [dropped] codex: `kit-status handoff`'s preconditions. "Prints the `HANDOFF_TEMPLATE` steps" is right, and refusing
  without a template contradicts nothing.
- [dropped] codex: "every `link` on the way" overstates the walk. The chain-of-links case is already in Known limits
  (CHANGELOG.md:74-78).
- [dropped] claude: "the floor only checks the logged entry for a brief already logged" (CHANGELOG.md:38-39).
  `run.sh:729` checks it every time, which is stricter, so it is harmless as written.

## Codex second opinion

- **Run:** `codex exec "Review the commit 959fa41 (…) against the base main per REVIEW.md. …"`. It gave 11 candidates:
  - 5 confirmed above: findings 3, 4, 6, 7 and 8, plus parts of 1 and 5;
  - 6 dropped above.
- **Not run:** `codex review --base main`. On this stacked branch, main..HEAD holds all of S5 (core-pipeline-places
  T11 and every core-status-people round, each already reviewed with Codex). That is outside T2's docs-only scope and
  this review's time budget.
