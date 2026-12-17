# core-0-8-2: plan

Four kit-issue fixes (K-18 to K-21: B-132, B-133, B-134, B-135) and release 0.8.2 (REL-0.8.2): one spec, one ship
branch `ship/core-0-8-2`. A patch: no adapter key, command, flag, default, hook file or installer change (repo D-8 A,
roadmap R2). Shaped like core-0-8-1.
Inputs: requirements.md (R1-R33, M1, M2), design.md, tasks.md (T1-T7), decisions.md (D-1 A, D-2 A; D-3 and D-4 raised
here). `kit-status decision list repo` has D-1 to D-10, all decided. Facts were read on main at `9f189e8`, whose code
and `tests/` are `v0.8.1`'s (`6cfb62b`), with the uncommitted roadmap-1-0 and backlog edits. Line numbers are its.

## Open questions

None open. The planner raised two, both decided A on 2026-12-16, and the spec now says so:
- **D-3** (T2): `git cherry` ignores white space, so R4(c) also compares the exact patches.
- **D-5** (T2, answered A 2026-12-16): patch ids ignore line numbers, so R4(c) also needs a commit of the start into
  which merging the branch changes nothing. Its tests go in their own file.
- **D-4** (T3): a refusal sets the phase to `review`, and the report warns about a refused spec the run didn't finish.

Nothing here needs a production action: syncing into a kit,
reinstalling, tagging, pushing and the PR are the user's (R32).

**Settled by the spec, the code or a precedent (noted so nobody asks again):**
- *The design builds, and no locked test breaks.* The planner prototyped K-18 to K-21 on a scratch clone and ran the
  whole `tests/run.sh`: 349 pass, 0 fail, shellcheck included. With the two skills' text changed too, exactly six
  locked tests fail, on the four sums T5 updates (Locked-file pre-scan).
- *Don't silence git in `kc_changed_paths`.* design.md "K-21" says to read "as `hw_repo_dirty` does", and that function
  has `2>/dev/null`. Locked `tests/test-verify-changed-fail.sh` wants git's error shown; with the redirect, 2 of its
  checks fail. Copy the exit sentinel, not the redirect.
- *tasks.md's T4 list misses one locked test:* `tests/test-kit-review-fixes.sh` stubs `git status` and `git diff`. It
  passes on the prototype and is in T4's verify.
- *R20 on a repo with no commits:* `git diff … HEAD` (`diff.sh:185`) exits 128 there, and 0.8.1 still writes the
  report. R22's failure covers the changed paths only, so the deleted-tests read must not fail such a repo. T4 tests it.
- *R1 and R3 differ only in a state `moab prep` can't make:* 0.8.1's line also names finished dependents. A dependent
  finishes before its dep is merged only when stacked, so it has a `.from`. T1's R3 fixtures leave that state out.
- *R4(c) and a revert:* a commit picked into the start and later reverted there still counts as held, as a merged and
  reverted branch does under 0.8.1's (a). R8's generator makes no reverts.
- *R10 is buildable from `run.sh`* without `lib/status/store.sh`: `.links.review` is read from
  `$MAIN/.agent/status/<slug>.json` with jq (`kit-status <slug> --json` doesn't show links), then REVIEW_PATHS through
  `ka_get`, with `{branch}` from the run file's `.specs[].ship`. A link may be an absolute path.
- *What a Moab stage's reviewer is told:* `agents/reviewer.md:39` and `agents/verifier.md:9` both say `{branch}` is
  `<prefix><slug>`, not the stage branch. A lead that follows them still gets the gate, because the verifier links that
  file (`verifier.md:29-30`) before `spec … done`, and the link comes first. In this repo the leads brief the stage
  branch's path, which R10 also finds. With neither (no link, and the review under `<prefix><slug>`), the command says
  "no review found" and where it looked, as design "K-20" accepts. T6 lists it under Known limits.
- *A re-review must land in the file the gate reads.* This repo's reviews often go to `<file>-r2.md`, leaving
  `fix-needed` in the first. R13's message names the file; T3 makes it say the new verdict goes there.
- *R14 works from `verified`:* `set_phase` (`lib/status/write.sh:125-137`) refuses only the user's phases. Prototype:
  `verified` → `review`, and `kit-status` then says to fix the findings and re-review. The run's guard and overlay
  aren't involved: `hawthorne spec *` is already allowed (`overlay.sh:152`), and `hw_kit` runs inside it, as today.
- *An approval after a not-ready finish* clears `.not_ready` (design: "absent otherwise") and sets the phase as 0.8.1.
- *`checkin.sh:72` still says to record a squash or rebase merge with `--merged`.* The spec leaves that file out, and
  following the line does no harm (D-2's context). Not changed.
- *The spec's line citations are right* (`run.sh:574`, `835`, `1009`, `1029`, `1092`; `report.sh:151`, `251`;
  `scan.sh:212`, `466`; `py.sh:23`; `js.sh:27`; `check.sh:173`), except decisions.md D-1's `skills/ship/SKILL.md:93`:
  the re-review is in the step starting there, on `:94`.
- *Sizes count the new tests, as core-0-8-1's did,* so T1 is M here and S in tasks.md.
- *M1 is met once D-3 and D-4 are answered.* No task is on its path; T1-T6 are on M2's.
- *No e2e task.* `kit-info slots e2e` gives the kit's Playwright slot (UI journeys, HTTP endpoints). This spec changes
  command-line tools and agent text; each new test drives `$CORE/bin/*` on scratch repos.
- *No formal model* (design "Formal model").

## Needs attention

1. **By day, in this order, before any task:**
   1. (Done 2026-12-16: D-3 and D-4 answered A; R4, R13, R15 and design.md updated.)
   2. The lead commits, on main, named paths only: `docs/specs/core-0-8-2/` and the roadmap-1-0 and backlog edits.
   3. The lead cuts `ship/core-0-8-2` from main.
2. **The render tests are red on the ship branch between T3's merge and T5's commit.** So T1, T2 and T4 merge first,
   then T3, then T5 at once. T3's verify leaves the six out. No `fast` or `full` on the ship branch counts in between.
3. **T5 is the user's, from the lead's action script, once T3's skill text is final.** The review (T6) comes after T5,
   so the lead has the two skills' text read before writing the script. A later fix to either skill needs a second script.
4. **T4 changes code the Stop hook runs: +1 review** (R29). A fix round touching `lib/kit-common.sh` gets its own review
   before release-check. Every fix round's brief forbids changes beyond the findings it names.
5. **File names now print as they are.** 0.8.1 printed git's quoted form, so an escape or carriage-return character in
   a name never reached the terminal, the report or the Stop hook's message. R18 escapes only a newline, as
   `hw_tree_dirty` does. The review looks at this; if it stays, T6 lists it under Known limits.
6. **R24's generator must not put a real newline and a literal `\n` in names that differ only there.** Both print the
   same line, so the list can't tell them apart.
7. **Moab sees a squashed stage only while test (b) holds.** A stage branch holds merge commits, so (c) never applies to
   it. If the base changes the same lines before Moab looks, `--merged` is still needed (Known limits).
8. **Long runs in the background, one at a time per checkout:** `agent-verify fast` (~15 min), `full`,
   `tools/release-check.sh` (~30 min). Never `full` beside release-check: the timing tests slow under load.
9. **The reviewer writes to the main checkout's absolute `.agent/review/` path,** or runs without worktree isolation
   (CLAUDE.local.md). Line 1 is `approve`, `fix-needed` or `spec-question`.

## How the plan is built

- **One package.** `agent-verify paths` shows one root and no package graph. `fast` is `tests/run.sh`, with shellcheck.
- **Verify lines** are the task's new tests plus the named locked tests, in one backticked command straight under each
  `### Tn` heading, where Hawthorne reads it. `fast` runs once per merge wave, in the background, never as a task's
  verify. `full` is the lead's, after T5 (T6).
- **Tests first, inside each id.** The test-writer writes only the new test files and commits `test(Tn): …`; the
  implementer fast-forwards to it (`git merge --ff-only <its branch>`), writes only the code files and commits
  `feat(Tn): …`. The new tests fail before the code and pass after. A wrong committed test is fixed in another new file.
- **Parallel waves** (owned files are disjoint):
  - wave 1: T1, T2, T4. T3's test-writer may start here too, once D-4 is answered;
  - wave 2: T3's implementer, from a ship branch holding T2 (both edit `lib/hawthorne/run.sh`);
  - wave 3: T5 (the user), then `fast` on the branch;
  - wave 4: T6; after the user merges: T7 (the lead, on main).
- **Frozen here:** every existing `tests/` file (T5's fixture edit is the user's), both mocks (additions only; none
  expected), `lib/adapter.sh`, ADAPTER.md, every file in `hooks/`, `lib/kit-rules.sh`, `lib/hawthorne/policy.sh`,
  `overlay.sh` and `session.sh`, the fold, `task_done`, `agents/`, `templates/`, the installer. A task that needs a
  file it doesn't own stops and reports it.
- **Rules for every new test file (R33, AGENTS.md Traps):** mode 100755 before its first commit; `shellcheck -x -S style`
  clean from the repo root; no run of twelve digits; `tests/test-clean.sh` passes. It sources `tests/lib.sh`, calls the
  core by path, works under `$WORK` on both mocks where the fix applies to both, and needs no git history of this repo.
  Capture first, then grep; no `while … done < <(cmd)` where empty would pass. Property tests print their seed.
- **In the agents' own commands:** commit named paths only, never `-A` or `.`; commit before reporting. Text naming an
  env file, a `.kit/` path or the user's Moab verbs goes through the file tools.

## Locked-file pre-scan

**The only locked edit is T5's:** `tests/fixtures/render-0.4.0.sha256`, 4 sums replaced and 1 header line added. It has
44 lines now (16 comments, 28 sums) and 45 after. The four are `{web,workspace}/skills/hawthorne/SKILL.md` and
`{web,workspace}/skills/moab/SKILL.md`. No key is added, so the two `kit-info-*.tsv` fixtures don't move.
- **Nine tests read the fixture.** Six fail until T5: `test-pipeline-isolation.sh`, `test-kit-info-render-stack.sh`,
  `test-pipeline-places-review-r1.sh`, `test-pipeline-places-review-s4-r2.sh`, `test-pipeline-specs-untracked.sh` (4
  checks each) and `test-hawthorne-fold-report.sh` (the 2 hawthorne sums). Three keep passing:
  `test-pipeline-notes-file.sh`, `test-pipeline-ship-handoff.sh`, `test-skill-ship-default.sh`. The last refuses the
  default ship skill's name on the ship lines' render; T5's header line doesn't use it.
- What each task must keep passing. All passed on the prototype:
  - T1: `test-moab.sh` (`:227` pins the line for an unstacked dependent), `test-moab-checkin-backlog.sh`,
    `test-moab-why-file-0-8-1.sh`;
  - T2: `test-hawthorne-init-unmerged-done.sh`, every other `test-hawthorne*.sh`, the two `test-contract*.sh` and the
    three `test-moab*.sh`. None pins a squash or rebase merge as unseen;
  - T3: every test that finishes a spec through `tests/stub-claude.sh`, which writes no review file: `test-contract.sh`,
    `test-moab.sh`, `test-steps-report.sh`, `test-steps-report-edges.sh` and the `test-hawthorne*.sh` runs. For the
    skill text: `test-lean-keys-0-8-0.sh`, `test-moab-why-file-0-8-1.sh`, `test-hawthorne-review-r1.sh`,
    `test-hawthorne-ship-base-sha.sh`, `test-hawthorne-preflight-stamp.sh`, `test-steps-docs.sh`;
  - T4: the git stubs (`test-verify-changed-fail.sh`, `test-kit-fail-closed.sh`, `test-kit-review-fixes.sh`),
    `test-verify-graph.sh` (pins that `graph.sh` runs no git status or diff of its own), `test-kit-common.sh`,
    `test-kit-stop-gate.sh`, every `test-verify-*.sh`. No locked test counts a committed rename's files (R19); the one
    rename in a verify test is the value scan's, which K-21 leaves alone. None wants `diff` to pass when git fails (R22);
  - T6: `test-release-files.sh`, `test-migration.sh`, `test-kit-info.sh`, `test-clean.sh`, `test-backlog-seed.sh` (48
    pass with the uncommitted roadmap rows), and `full`.
- `hw_tree_dirty` and `hw_repo_dirty` aren't touched, so `test-hawthorne-dirty-newline-names.sh` isn't at risk.

## Tasks

### T1: The waiting line skips a stacked dependent (K-18, B-132; tasks.md T1)
- verify: `bash tests/test-moab-status-stacked-0-8-2.sh && bash tests/test-moab-checkin-backlog.sh && bash tests/test-moab.sh`
- goal: "merge <stage>'s review before … can start from the base" names only unfinished dependents not stacked on that
  stage, and isn't printed when none is left
- requirements: R1, R2, R3, R33
- size: M (`view.jq` 3 lines; the test ~90)
- milestones: M2
- owns:
  - tests (test-writer): `tests/test-moab-status-stacked-0-8-2.sh` (new), on a `campaign.json` the test writes:
    - R1, R2: S4 depends on finished, unmerged S3 with `.from` S3 (prepped, running, stopped): no line, and the
      check-in's "Reviews to merge" still lists S3; a second dependent S5 with no `.from`: the line names S5 alone; a
      finished dependent isn't named; S4 prepared afresh (`.from` null): the line is back;
    - [PROPERTY] R3: generated campaigns with no `.from` (Settled's state left out) give `moab status`, `--json` and
      `kit-status campaign` output equal to a core copy holding 0.8.1's `waiting` entry.
  - code (implementer), design "K-18": `lib/moab/view.jq`, the entry at `:56-58`. No new field in `--json` (R3).
- deps: none
- risk: low. One computed line; nothing stored changes.

### T2: A rebase or squash merge counts as merged (K-19, B-133; tasks.md T2)
- verify: `bash tests/test-git-holds-0-8-2.sh && bash tests/test-git-holds-place-0-8-2.sh && bash tests/test-hawthorne-init-squash-merged-0-8-2.sh && bash tests/test-hawthorne-init-unmerged-done.sh && bash tests/test-hawthorne-init-ship-plan-0-8-1.sh && bash tests/test-moab.sh`
- goal: `git_holds` decides "merged" for init's check on done tasks and for Moab's merge detection, and init also uses
  the campaign's own record
- requirements: R4, R5, R6, R7, R8, R9, R33 (D-3)
- size: M (code ~45 lines; the two tests ~220)
- milestones: M2
- owns:
  - tests (test-writer):
    - `tests/test-git-holds-0-8-2.sh` (new), R4, R7: true for an ancestor, a squash of several commits, a rebase, a
      cherry-pick, each also after later unrelated commits, and a rebase whose lines the start changed later (c only);
      false for unmerged work, one commit of two picked, a branch holding a merge commit that only (c) could match, a
      missing ref, unrelated histories, and git failing in each test (a stub); D-3's white-space case. No ref, index or
      work-tree file changes. Moab marks a squashed stage merged without `--merged`, only when every repo's tip is held;
      `--merged` still works on it.
    - `tests/test-hawthorne-init-squash-merged-0-8-2.sh` (new), both mocks, R5, R6, R8, R9: a squash-merged done task
      passes init; T2 changed T1's lines and the stage was squashed: refused without `--campaign`, passes with a
      `merged_at` stage whose tip holds the branch; refused when that stage isn't merged, the tip is another repo's, the
      start lacks the base's tip, or `campaign.json` is missing or damaged; the refusal is 0.8.1's text plus one line;
      [PROPERTY] R8 over mixed branches: exit 2, and no run file or `current`.
    - `tests/test-git-holds-place-0-8-2.sh` (new), R4(c), R8, D-5: the same lines added to another of two identical blocks
      aren't held, alone and beside a real rebase; a rebase whose lines the start changed later still is.
  - code (implementer), design "K-19" with D-3's and D-5's answers:
    - `lib/common.sh`: `git_holds`, beside `base_ref`;
    - `lib/hawthorne/run.sh`: `hw_unmerged_done` (`:343-360`), its call (`:431`), and the record lookup. Nothing else;
    - `lib/moab/stage.sh`: the test at `:60` and the comment at `:49-50`.
- deps: none for the test-writer, except D-3's case; D-3 answered for the implementer
- before committing: T2's pre-scan list, in the background.
- risk: high. Calling unmerged work merged starts a stage without its code. Every doubt is "not held"; R8 is the check.

### T3: The verdict gate, the not-ready finish and the skills' text (K-20, B-134, D-1 A, D-2 A; tasks.md T3)
- verify: `bash tests/test-hawthorne-spec-verdict-0-8-2.sh && bash tests/test-contract.sh && bash tests/test-steps-report.sh && bash tests/test-steps-report-edges.sh && bash tests/test-moab-why-file-0-8-1.sh && bash tests/test-steps-docs.sh`
- goal: `hawthorne spec <slug> done` refuses an unapproved review once, then finishes the spec as not ready, and the
  morning report and both skills say so
- requirements: R10, R11, R12, R13, R14, R15, R16, R17, R33 (D-4)
- size: M (code ~50 lines, skills ~4; the test ~180)
- milestones: M2
- owns:
  - tests (test-writer): `tests/test-hawthorne-spec-verdict-0-8-2.sh` (new), both mocks:
    - R10: the link wins, including a stage run whose link names `<prefix><slug>`'s review; else the first REVIEW_PATHS
      file that exists, `{branch}` being the run's ship branch; `Approve` in any case counts;
    - R11, R12: approved: 0.8.1's fields and phase; no file: the same, plus one line naming the path looked for;
    - R13: `fix-needed`, an empty line 1 and an unreadable file: exit 2, unfinished, recorded, the message's five parts,
      no change report kept, and `hawthorne next` offers the spec again;
    - R14: a second unapproved call, or `spec-question` at once: exit 0, not ready, phase `review` from `verified` and
      with a READY evidence file; a spec covered in part keeps its phase; `--partial` skips the gate;
    - R15 (D-4): the report's line is the first under the spec's heading, and a verdict with control characters is clean;
    - an approval after a not-ready finish clears it;
    - [PROPERTY] R16: generated verdict sequences: at most one refusal a run, also across a resume, and the phase never
      reaches `verified` or `handoff` through this command unless the review approves or doesn't exist;
    - R17: both skills, rendered on both mocks with no `{{`, hold the new text.
  - code (implementer), design "K-20" with D-4's answer:
    - `lib/hawthorne/run.sh`: `cmd_spec` (`:835-870`) and a path helper beside it. The message names the reviewer
      through `AGENT_REVIEWER` and says the new verdict goes in the file it read. T2's functions aren't touched;
    - `lib/hawthorne/report.sh`: one line after `### <slug>` (`:177`), before "Partial:";
    - `skills/hawthorne/SKILL.md:157` and `skills/moab/SKILL.md:66`: R17's text only.
- deps: T2 (the same file); D-4 answered
- before committing: T3's pre-scan list. Only the six fixture readers may fail; the implementer reports the four lines
  `SHOW_SUMS=1 bash tests/test-pipeline-isolation.sh` computes.
- risk: medium. It can refuse in an unattended run; R16 bounds that to once a spec.

### T4: Every changed path, read exactly (K-21, B-135; tasks.md T4)
- verify: `bash tests/test-changed-paths-0-8-2.sh && bash tests/test-verify-diff-paths-0-8-2.sh && bash tests/test-verify-diff.sh && bash tests/test-verify-changed-fail.sh && bash tests/test-verify-graph.sh && bash tests/test-kit-common.sh && bash tests/test-kit-fail-closed.sh && bash tests/test-kit-review-fixes.sh && bash tests/test-kit-stop-gate.sh`
- goal: the change report, `kit_changed_source` and the untracked-file scan read git's paths NUL-separated through one
  function, so no file name hides a risk path
- requirements: R18, R19, R20, R21, R22, R23, R24, R33
- size: M (code ~45 lines; the two tests ~220)
- milestones: M2
- owns:
  - tests (test-writer):
    - `tests/test-changed-paths-0-8-2.sh` (new), both mocks, R18, R19, R23, R24: each special name, untracked, modified,
      staged, deleted and committed; a rename, staged or committed, lists both paths, a copy only the new one; a git
      failure returns 1 with git's error shown; [PROPERTY] R24 (Needs attention 6); [PROPERTY] R23 against a core copy
      holding 0.8.1's two functions, the Stop gate's exit included;
    - `tests/test-verify-diff-paths-0-8-2.sh` (new), R20, R21, R22: the spec's four table rows read RISK; the deleted
      `tests/é.test.ts` is listed, a moved test isn't; semgrep (a stub logging its arguments) gets a new file with a
      quoted name; `diff` with git failing exits 1 at "changed files", in a repo and in a workspace; a repo with no
      commits still gets a report.
  - code (implementer), design "K-21":
    - `lib/kit-common.sh`: `kc_changed_paths` above `kc_repo_changed` (`:54-67`), which calls it with `--files`. Git's
      stderr stays visible (Settled);
    - `lib/verify/diff.sh`: `files` (`:135-137`) and `removed` (`:185-187`) in `diff_collect`; a failure is
      `fail_now 'at "changed files"'`;
    - `lib/verify/scan.sh`: `av_semgrep_new`'s loop (`:205-212`) reads NUL-separated.
- deps: none
- before committing: every `tests/test-verify-*.sh`, `test-kit-*.sh` and `test-stamp*.sh`, in the background.
- risk: high. The Stop gate and every verify mode read this list; an empty list on failure would pass unverified work.
  +1 review for a fix round (Needs attention 4).

### T5: The user's locked edit: 4 render sums and a header line (R25; tasks.md T5)
- verify: `bash tests/test-pipeline-isolation.sh && bash tests/test-kit-info-render-stack.sh && bash tests/test-pipeline-places-review-r1.sh && bash tests/test-pipeline-places-review-s4-r2.sh && bash tests/test-pipeline-specs-untracked.sh && bash tests/test-pipeline-notes-file.sh && bash tests/test-pipeline-ship-handoff.sh && bash tests/test-hawthorne-fold-report.sh && bash tests/test-skill-ship-default.sh`
- goal: the fixture holds the hawthorne and moab skills' sums as T3 left them, committed `test(T5): …` by the user
- requirements: R25, R33
- size: S (5 lines)
- milestones: M2
- owns: `tests/fixtures/render-0.4.0.sha256` (the user's). The lead's `.agent/actions/27-core-0-8-2-render-sums.sh` (the
  next free number; ignored, not committed).
- how, once T3 is merged and the skills' text is final (Needs attention 3), in the main checkout on the ship branch:
  1. The lead takes the 4 lines from `SHOW_SUMS=1 bash tests/test-pipeline-isolation.sh`, and recounts the readers on the
     branch's HEAD (`grep -l render-0.4.0 tests/*.sh`: 9, and no new test).
  2. The lead writes the script with the file tools. It checks the branch and a clean tree, replaces exactly those 4
     lines, adds one `#` line after the last header line naming core-0-8-2, T3, B-133 and B-134, runs the nine readers,
     and commits only that file.
  3. The user runs it; the lead records `kit-status set core-0-8-2 task T5 done --owner user`.
- tests: the nine committed readers. No test-writer.
- deps: T3
- risk: low. Sums only; the readers catch a wrong or missing line.

### T6: Release 0.8.2: files, review, release-check, tarball (REL-0.8.2; tasks.md T6)
- verify: `bash tests/test-release-files.sh && bash tests/test-migration.sh && bash tests/test-kit-info.sh && bash tests/test-clean.sh && bash tests/test-backlog-seed.sh && bash tests/test-lean-keys-0-8-0.sh && grep -q "^release-check: PASS 0\.8\.2 (.*, sha256 $(cut -d' ' -f1 dist/agent-kit-core-0.8.2.tar.gz.sha256))" .agent/tmp/release-check-0.8.2.log && (cd dist && sha256sum -c agent-kit-core-0.8.2.tar.gz.sha256) && test "$(tar -xzOf dist/agent-kit-core-0.8.2.tar.gz agent-kit-core-0.8.2/VERSION)" = 0.8.2`
- goal: the repo describes 0.8.2, the branch is reviewed with the second opinion and fixed, release-check passes on its
  head, and make-release builds the tarball once from it
- requirements: R26, R27, R28, R29, R30, R31 (the ticks), R32, R33
- size: M (VERSION 1, CHANGELOG ~45, MIGRATION ~30, roadmap 5)
- milestones: M2
- owns: `VERSION`; `CHANGELOG.md` (the new entry above `:3`); `MIGRATION.md` (only `## 0.8.1 to 0.8.2`, after the last
  section, `:759`); `docs/specs/roadmap-1-0/tasks.md` (the five `## v0.8.2` rows). Fix rounds own the files of the
  findings they name. `.agent/review/`, `.agent/tmp/release-check-0.8.2.log` and `dist/` are ignored.
- steps, in the main checkout on `ship/core-0-8-2`, clean tree:
  1. After T5: `agent-verify full`, in the background. A FAIL stops here.
  2. One commit, `release: 0.8.2 (VERSION, CHANGELOG, MIGRATION 0.8.1 to 0.8.2)`:
     - CHANGELOG as R26 says, dated `date -u +%F` at the commit. `Tests:` lists exactly `git diff --name-only v0.8.1 HEAD
       -- tests/` and names T5 as the user's edit. `**Known limits**`: a squash whose lines changed since, outside a
       campaign or before Moab looked; a review found by neither link nor ship branch; control characters in file names
       (Needs attention 5); B-140; and what D-3 and D-4 leave.
     - MIGRATION as R27 says, shaped like `## 0.8.0 to 0.8.1`: one command per fence, no kit's name, and never a second
       ``| `SECOND_OPINION_CMD` (0.8.0) |`` row.
     - The re-approval line: `hw_approval_hash` (`lib/hawthorne/overlay.sh:364-368`) hashes the overlay and the run
       file's tasks, budget, retries, max_usd, delegation and, for a campaign, `ship` and `from`. This plan changes none
       of them. Run `git diff v0.8.1 -- lib/hawthorne/overlay.sh templates/` on the branch and write what it shows.
     - R28: compare `KA_KEYS` and `KA_FUNCTIONS` with v0.8.1's, each from a child bash sourcing that commit's
       `lib/adapter.sh`. A difference stops the task with a brief.
  3. A second commit ticks the roadmap: `- [x] <row>: core 0.8.2, core-0-8-2 (B-<n>)` for K-18 to K-21, and the same
     without a B-id for REL-0.8.2, as 0.8.1's rows.
  4. The review of `main...HEAD` with the second opinion: R1-R33, K-21 as hook code, Needs attention 5, and every
     MIGRATION step followed literally. Then a fix round on the confirmed findings only, and a round-2 review of the fix
     diff. A fix that moves a skill's text needs a second T5 script before step 6.
  5. After every fix round: the `Tests:` list again.
  6. `agent-verify full` again, in the background, if anything was committed after step 1.
  7. `tools/release-check.sh > .agent/tmp/release-check-0.8.2.log 2>&1`, in the background, alone.
  8. Only after `release-check: PASS 0.8.2`: `tools/make-release.sh`, once, never `--force`.
  9. The verify line; the tarball's path, commit and sha256 go in the evidence.
- never: tag, push, merge, open a PR, sync into a kit or run `tools/kit-install.sh` for real (R32).
- tests: already committed. No test-writer.
- deps: T1, T2, T3, T4, T5
- risk: medium. Every kit that syncs reads these files; a wrong re-approval line strands a prepared run.

### T7: The backlog, on main after the user merges (tasks.md T7)
- verify: `kit-status backlog list --status all --json | jq -e '[.[] | select(.num as $n | [132,133,134,135] | index($n)) | select(.status | test("^done core 0\\.8\\.2, core-0-8-2"))] | length == 4'`
- goal: B-132 to B-135 `done "core 0.8.2, core-0-8-2"`, and the follow-ups filed
- requirements: R31
- size: S
- milestones: none
- owns: `docs/specs/backlog.md`, through `kit-status backlog` only, on main
- how: `kit-status backlog set B-<n> done "core 0.8.2, core-0-8-2"` for each; `kit-status backlog add` for "Out of
  scope"'s two entries (not-ready nights and `UNATTENDED_NIGHTS=2`; the stack modules' quoted names) and the review's
  `## Backlog` lines; then `kit-status set core-0-8-2 task T7 done --owner lead`.
- tests: none apply; the verify line reads the result.
- deps: T6, and the user's merge of `ship/core-0-8-2`
- risk: low.

## Estimate

An estimate, not a commitment, from core-0-8-1, the same kind of patch, run by day on 2026-12-15 (its commits and status
history):
- spec committed to its last fix merge, six fix tasks in parallel: 1 h 02 min. The slowest took 25-40 min each;
- the user's locked edit: 5 min after that merge;
- release files, review, one fix round, round 2, `full`, release-check and make-release: 1 h 25 min;
- 2 h 31 min in all.
This plan has four fix tasks instead of six, but T3 waits for T2. Locked tests timed here: `test-moab.sh` 89 s,
`test-steps-report.sh` 45 s, `test-kit-common.sh` 37 s, `test-verify-graph.sh` 29 s, `test-steps-report-edges.sh` 26 s,
`test-kit-fail-closed.sh` 22 s; `test-contract.sh` took 51 s in 0.8.1's plan. Each verify line should finish in about 2
to 4 minutes, inside the 600 s foreground limit; T6's is the slowest.

| step | points | estimate |
|---|---|---|
| T1, T2, T4 in parallel | 6 | 35-50 min |
| T3, after T2 | 2 | 25-40 min |
| T5: the lead's script | 1 | 10 min, plus the user's turn |
| T6: `full`, files, review, one fix round and round 2, release-check, tarball | 2 | 1 h 25 - 2 h |
| T7, after the merge | 1 | 5-10 min |
| **total** | **12** | **about 2 h 40 - 3 h 50 of agent time**, plus the user's turns (D-3 and D-4, T5, the merge) |

M2 (2026-12-16) holds if D-3 and D-4 are answered by that morning. What would move it: a third review round on K-21
(about 30-45 min, a guess), or a skill fix after T5 (a second locked edit).

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | M | - | M2 | moab status skips a dependent stacked on the stage in the waiting line (K-18, B-132) |
| T2 | M | - | M2 | git_holds: a rebase or squash merge counts as merged, in init and Moab, plus the campaign's record (K-19, B-133; D-3) |
| T3 | M | T2 | M2 | hawthorne spec done refuses an unapproved review once, then finishes not ready; report line, two skills (K-20, B-134; D-4) |
| T4 | M | - | M2 | kc_changed_paths: the change report, changed source and untracked scan read every path exactly (K-21, B-135; +1 review) |
| T5 | S | T3 | M2 | The user's locked edit: 4 render sums and a header line in render-0.4.0.sha256 |
| T6 | M | T1,T2,T3,T4,T5 | M2 | Release 0.8.2: VERSION, CHANGELOG, MIGRATION, ticks, review, release-check, tarball |
| T7 | S | T6 | - | The backlog: B-132 to B-135 done and the follow-ups filed, by the lead on main after the merge |

M2's critical path is T2 → T3 → T5 → T6. T7 is on no milestone's path.

```mermaid
graph TD
  T1["T1 waiting line (M)"] --> T6
  T2["T2 git_holds (M; D-3)"] --> T3["T3 verdict gate, skills (M; D-4)"]
  T4["T4 changed paths (M; +1 review)"] --> T6
  T3 --> T5["T5 render sums (S; the user)"]
  T5 --> T6["T6 release files, review, release-check, tarball (M)"]
  T2 --> T6
  T3 --> T6
  T6 --> T7["T7 backlog (S; lead, after merge)"]
```
