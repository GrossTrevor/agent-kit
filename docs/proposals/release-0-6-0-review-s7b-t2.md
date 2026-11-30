fix-needed

# release-0-6-0 T2 review (S7b, docs only), with the Codex second opinion

Branch `ship/core-0-4-0-s7b-release-0-6-0` at `5ba2c18` (merge of `9b99fd9 feat(T2)`). Scope: `git diff HEAD^1 HEAD`,
which adds `VERSION` 0.6.0, CHANGELOG.md's `## 0.6.0 (2026-11-30)` and MIGRATION.md's `## 0.5.0 to 0.6.0`. Read against
plan.md's T2 section and its "before committing" list, both release-notes.md files, the 0.5.0 review
(`release-0-5-0-review-s5b-t2.md`) and the code.

**Verdict: fix-needed.** Eight findings, all low and all docs-only fixes to `CHANGELOG.md` and `MIGRATION.md`. None
fails open and none needs a decision. Three are claims that a repro shows false (T2-1 to T2-3). The fixes go in before
T3 builds the tarball (plan.md Needs attention 2).

Not run, as the lead asked: `agent-verify` (including `diff`, so there is no change report) and `tests/run.sh`. Run
here: `tests/test-release-files.sh` (44/44), `tests/test-migration.sh` (208/208), `tests/test-clean.sh` (3/3).

Repros are in `.agent/tmp/review-s7b-rel/`. Each runs as `bash <path>`, under tests/lib.sh's scratch `$WORK`, with a
scratch kit built as `tests/test-enable-personal.sh` builds one. They are read-only on the repo:
- `repro-migration-hook.sh`: CASE1 to CASE5;
- `repro-staging.sh`: CASE A and B;
- `ids.sh`: where each cited review id is defined;
- `lines.sh`: line lengths, twelve-digit runs and names.

## What holds

- **R1, R2.** VERSION is `0.6.0`. The first heading is `## 0.6.0 (2026-11-30)`, which matches the commit's UTC date
  (15:28Z). There is no `## Unreleased`.
- **R6.** `git diff 060f3d2 HEAD -- lib/adapter.sh` adds exactly 4 `KA_KEYS`, and nothing to `KA_FUNCTIONS`. Each key
  is in MIGRATION's "New keys" with the adapter's default:
  - `RUN_FOLD_FIXUPS` `off`;
  - `ENABLE_CORE_FILES` `on`;
  - `ENABLE_PRECOMMIT` `hookspath`;
  - `PROJECT_NOTES_FILE` `AGENTS.md`.

  "No new adapter.sh function" is said in so many words, and it is true.
- **R3, release-notes bullets.** Every bullet of both release notes is in the entry, with all its parts. Apart from
  T2-5, every Known limit of both is either in the Known limits block or folded into a behaviour bullet (worktree-mode
  never folds, the admin-dir read, the env refusal, the empty-commit after-check). That includes S7B-4, S7B-5 (D-4 A
  and D-6), S7B-9 (D-5), R2-1 to R2-6 and the later-worktree limit (in R2-1). Each personal-enable and fold limit says
  "still open in 0.6.0".
- **The implementer's additions, checked in the code:**
  - `hawthorne overlay --add` refuses a rebase rule through `hw_rule_problem` → `hw_forbidden`
    (`lib/hawthorne/overlay.sh:214,318-321`), and `kit-info forbidden` prints `hw_forbidden_list`
    (`bin/kit-info:772-775`, `policy.sh:64`);
  - the start record falls back from the ship branch's sha to `from`'s, then the base's (`run.sh:818-821`). It is
    written at `task … start` whatever `RUN_FOLD_FIXUPS` says (`run.sh:477-480`);
  - the run's Markdown gains a `## Folds` section (`run.sh:116-123`);
  - `Bash(hawthorne fold *)` is a needed rule only when `RUN_FOLD_FIXUPS=on` (`overlay.sh:154`);
  - the skill lines are in `skills/hawthorne/SKILL.md:157-160`.
- **Exit codes and "changes nothing".**
  - Off is exit 2 with nothing changed (`run.sh:1036`, `die` is exit 2).
  - Refusals are exit 3, recorded by `hw_fold_refuse` (`run.sh:852-857`). Every pre-rebase refusal comes before any git
    write.
  - "Nothing to fold" is exit 0 with no record (`run.sh:948`).
  - The entry doesn't say "changes nothing" for a refusal.
- **Health FAILs.** All four keys' value FAILs are listed (`bin/kit-info:478-482`), and so is each gitdir FAIL
  (`bin/kit-info:353-423`), apart from T2-2's wording.
- **The hook step works when followed literally** (`repro-migration-hook.sh` CASE1):
  - the rendered line in MIGRATION is byte-equal to the one `kit-enable` prints;
  - with it added before the team hook's `exit 0`, health has no `pre-commit` FAIL;
  - a commit with a staged synthetic secrets-style file is refused by the core's check ("refusing to commit …");
  - a later enable prints no step.
- **The move from hookspath to gitdir works** (CASE3): health has no `pre-commit` line, and the core's check runs on
  commit. T2-8 is the one gap.
- **Tests bullet.**
  - `--diff-filter=A` on `060f3d2..HEAD -- tests/` lists 17 test files and 1 fixture, and the entry names all of them.
  - `--diff-filter=M` lists the 4 pipeline tests (`ADDED_060`: D-1 A for three, D-3 A for `test-pipeline-skills.sh`),
    the 2 `.tsv` fixtures (4 rows each), the web mock (all 4 keys) and the workspace mock (`RUN_FOLD_FIXUPS` only). That
    is exactly as stated.
  - The r4 edit (`b86618b`, D-5 A) is named.
  - `render-0.4.0.sha256` and `morning-actions-0.4.0.txt` are unchanged since `060f3d2`, so "a default render and
    report are as before" holds.
- **R7.** A case-insensitive pattern-file scan of the 236 added lines found no kit, person, host, cloud or service
  name, URL, address or twelve-digit run (`lines.sh`; the pattern file is deleted). The one regex hit is `@AGENTS.md`.

## Findings

- [confirmed] **T2-1, low, wrong.** CHANGELOG.md:66-67: "A second run changes nothing and prints no step."
  - **Evidence:** `repro-migration-hook.sh` CASE1b. Before the user adds the line, a second enable exits 0 and prints
    the step again (1 step header, the line once). ADAPTER.md:459-460 has the condition the entry dropped: "A second
    run, with E the core's hook or holding the line, changes nothing and prints no step."
  - **Fix:** "A second run, once the hook git runs is the core's or holds that line, changes nothing and prints no
    step; until then it prints the step again."
  - **Source:** claude and codex.
- [confirmed] **T2-2, low, wrong.** CHANGELOG.md:76 and MIGRATION.md:431: "prints each fix as a step". MIGRATION.md
  also lists the bad-`KIT_NAME` case under "FAILs `pre-commit`".
  - **Evidence:**
    - Steps are printed only for a hook that doesn't run the core's check (add the line, or create it) and for a hook
      that isn't executable (`bin/kit-info:425-447`).
    - `repro-migration-hook.sh` CASE4: an empty `KIT_NAME` gives `FAIL pre-commit KIT_NAME is empty` and 0 steps.
    - CASE5: a hooks directory symlinked outside the git directory gives a `FAIL pre-commit … resolves outside` and 0
      steps.
    - A `KIT_NAME` that isn't a name FAILs as `adapter`, not `pre-commit` (`bin/kit-info:357`). The CHANGELOG has
      that right; MIGRATION's sentence doesn't.
  - **Fix (CHANGELOG.md:76):** "… or not a name (`adapter`). For a hook that doesn't run the core's check or isn't
    executable, it prints the fix as a step."
  - **Fix (MIGRATION.md:426-431):** "… and for a hooks directory or companion that resolves outside the git directory
    or an empty `KIT_NAME`; a `KIT_NAME` that isn't a name FAILs `adapter`. It WARNs on a companion that is missing,
    not executable or not the current render. For a hook that doesn't run the check or isn't executable, it prints the
    fix as a step."
  - **Source:** claude and codex.
- [confirmed] **T2-3, low, wrong.** MIGRATION.md:422-423: "doesn't stage a path … that `git add` couldn't stage: it
  lists it as 'not staged' and stages the rest". CHANGELOG.md:83-84: "a created path that `git add` can't stage is
  listed too … and the rest is staged".
  - **Evidence:** enable runs one `git add` for every path that isn't ignored. On any failure it lists all of them as
    "git add failed" (`tools/kit-enable.sh:283-287`), and nothing is retried.
    - `repro-staging.sh` CASE B (one ignored path, plus an `index.lock` so `git add` fails) lists the ignored path and
      all 4 others as "not staged: git add failed", and the index stays empty.
    - CASE A (the ignored path only) does stage the rest, so the ignored-path claim holds.
  - **Fix (MIGRATION):** "`kit-enable` doesn't stage a path it created that git ignores: it lists it as 'created (not
    staged: ignored)' and stages the rest. If `git add` itself fails, it lists every path it gave it as 'created (not
    staged: git add failed)'. In 0.5.0 one ignored path made the whole `git add` fail."
  - **Fix (CHANGELOG.md:82-84):** the same two sentences, in place of "and a created path … and the rest is staged."
  - **Source:** claude and codex.
- [confirmed] **T2-4, low, wrong.** CHANGELOG.md:22-23: "What it refuses (exit 3, the reason recorded …): a ship
  branch that doesn't exist in the repo".
  - **Evidence:** in a workspace (`kc_multi`), `hw_fold_repo` returns 0 with no record for a repo without the ship
    branch (`lib/hawthorne/run.sh:936-938`). It does the same when `--repo` names that repo (`run.sh:1047-1051`). Only a
    single repo refuses.
  - **Fix:** "a ship branch that doesn't exist (in a single repo; in a workspace a repo without it is skipped, exit 0,
    nothing recorded)".
  - **Source:** codex and claude.
- [confirmed] **T2-5, low, citation.** CHANGELOG.md:113: "`docs/specs/core-hawthorne-fold/review-s6-r2b.md` G3, G6,
  H2". CHANGELOG.md:106: "(review-s6-r1.md F8, review-s6-r2.md G7)".
  - **Evidence:** G3 and G6 are defined in `review-s6-r2.md:28-29,65,72`. `review-s6-r2b.md:95-96` only says their
    limits were added, and it defines H2 (`:32`). Line 106 gives no directory, where every other citation in the block
    does (`ids.sh`).
  - **Fix:** ":113 `docs/specs/core-hawthorne-fold/review-s6-r2.md` G3 and G6, `-r2b.md` H2;" and ":106
    (`docs/specs/core-hawthorne-fold/review-s6-r1.md` F8, `-r2.md` G7)".
  - **Source:** claude.
- [confirmed] **T2-6, low, wording.** CHANGELOG.md:135: "A fix for both prints is planned for 0.6.1 (D-6 A)."
  - **Evidence:** nothing in the entry says what "both prints" are. The source is core-hawthorne-fold decisions.md D-6:
    "fix both prints (hw_repo_dirty, hw_tree_dirty) in 0.6.1".
  - **Fix:** "A fix to both dirty-tree reads (`hw_repo_dirty`, `hw_tree_dirty`) is planned for 0.6.1 (D-6 A)."
  - **Source:** claude.
- [confirmed] **T2-7, low, step.** MIGRATION.md:404-406: the line sits in a fence indented two spaces, inside a list
  item.
  - **The problem:** health matches it as a whole line, exactly (`kc_holds_line`, `lib/common.sh:313-321`). A Markdown
    renderer drops the indent. Copied from the file as it is (in a terminal or an editor, where kits read MIGRATION.md
    after a sync), the line keeps two leading spaces.
  - **Evidence:** `repro-migration-hook.sh` CASE2. With the raw line, the commit still runs the core's check (git
    doesn't mind the indent), but health FAILs `pre-commit … neither is the core's hook nor runs it`.
  - **Fix:** add after the fence: "Put it on a line of its own with nothing before it, no leading spaces: health
    matches the whole line." Or end the list item and put the fence at column 0, as ADAPTER.md:454-456 does.
  - **Source:** claude.
- [confirmed] **T2-8, low, step.** MIGRATION.md:409-411 (the move from hookspath to gitdir) "delete
  `.githooks/pre-commit` …".
  - **The problem:** under hookspath, enable staged `.githooks/pre-commit` (`tools/kit-enable.sh:255`), so it is usually
    committed. Deleting it leaves a tracked deletion.
  - **Evidence:** `repro-migration-hook.sh` CASE3. `git status` shows ` D .githooks/pre-commit`, and the next step
    MIGRATION gives ("Re-run `kit-info health`") FAILs `tree … not clean: D .githooks/pre-commit` until the deletion is
    committed. In a repo a team owns, that commit is a change the team sees.
  - **Fix:** append "Commit that deletion (in a repo a team owns, through its usual review); until then `kit-info
    health` FAILs `tree`."
  - **Source:** claude.

## Dropped

- [dropped] claude: MIGRATION.md:376 is 143 characters. It is the sync command, one command in a `bash` fence that must
  stay pasteable as one line (copy-ready steps). It is identical to 0.5.0's MIGRATION.md:320, which shipped, and
  `tests/test-release-files.sh` and `tests/test-migration.sh` pass. Every prose line is at most 120.
- [dropped] claude and codex: "the overlay refuses it now" (MIGRATION.md:412-413) implies a new refusal. Since 0.5.0
  lint has refused a `git rebase *` rule (`060f3d2:lib/hawthorne/overlay.sh`, the `git $second` allowlist). But a
  wrapper-first rule (`timeout 60 git rebase *`) passed 0.5.0's check and is refused now through `hw_forbidden`, so
  the claim is true. The step is harmless.
- [dropped] claude: core-enable-personal D-5 and D-6 aren't in decisions.md yet (`kit-status decision list` shows D-1
  to D-4). They are briefs in `docs/proposals/core-enable-personal-review-s7b-r1.md` and `-fix-s7b.md`, and the entry
  names both files. **Note for the lead:** file D-5 before D-6, so `decision add` gives them the ids the CHANGELOG and
  release notes already use.
- [dropped] codex: the fixup-target and malformed-subject refusals aren't all listed, and "nothing to fold" comes before
  the other checks. The list is a summary, every omitted case refuses (fails closed), and the exit-0 sentence is exact.
- [dropped] codex: a start can be backfilled on a later task start, and the lookup "reads" `.starts`. The release notes
  word it the same way. The lookup reads only to skip what is recorded, so nothing is misstated for a kit.
- [dropped] codex: a post-rebase refusal changes the reflog, and its record can fail to write. The reflog claim is tied
  to the pre-rebase refusal list (CHANGELOG.md:22). The reset path is described separately (:31-32), and the record
  that couldn't be written is the H2 known limit (:142-144).
- [dropped] codex: the morning report skips a spec with no done task or no ship branch. A fold runs after the tasks
  are done, on the ship branch, so it can't miss a fold that happened.
- [dropped] codex: the built-in redaction matches exactly twelve digits, not "twelve or more". That is the release
  notes' wording, a kit's `IDENTIFIER_PATTERNS` can redact more, and the limit already sends the reader to the run
  file.
- [dropped] codex: with `on`, `Bash(hawthorne fold *)` can be left out when an existing allow rule covers it. That is
  how every needed rule works (`overlay.sh:326`); the command is allowed either way.
- [dropped] codex: under gitdir enable still writes `ENABLE_FILES` into the worktree. The sentence is about the hook
  (the release notes' and ADAPTER.md:443's wording), and MIGRATION's team-owned bullet says a kit item writes the
  marker.
- [dropped] codex: D-2 A's stale-render FAIL versus a companion's WARN. Both limits are stated, D-2 A for a hook that is
  the core's render and S7B-5 for the companion, verbatim from the release notes.
- [dropped] codex: the relative-gitdir detail was dropped. CHANGELOG.md:35-36 keeps it ("each worktree's admin dir under
  the common dir itself, so a worktree made with git's relative paths folds").

## Codex second opinion

- **Run:** `codex exec "Review only the last commit (git diff HEAD^1 HEAD): VERSION 0.6.0, CHANGELOG.md's 0.6.0 entry
  and MIGRATION.md's … Report only claims you can show are false or misleading against the code …"`, read-only.
- **Result:** 13 candidates.
  - 4 confirmed, matching claude's: T2-1, T2-2, T2-3 and T2-4.
  - 9 dropped above (the overlay one together with claude's).
- **Not run:** `codex review --base main`. main..HEAD holds all of S7's core-enable-personal work, which has had its own
  rounds with Codex. That is outside T2's docs-only scope.
