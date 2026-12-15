# core-0-8-1: plan

Six campaign-tooling fixes (K-12 to K-17: B-85, B-107, B-123, B-108, B-116, B-95) and release 0.8.1 (REL-0.8.1), one
spec, one ship branch `ship/core-0-8-1`. A patch: no adapter key, no changed default, no adapter.sh function; one new
flag, `--why-file` (repo D-10 A, D-8 A, roadmap R2). Shaped like core-0-6-1 (fixes, tests first in new files) with
release-0-8-0's release steps folded into T8.
Inputs: requirements.md (R1-R28, milestones M1 and M2), design.md, tasks.md (T1-T9), decisions.md (D-1 A). `kit-status
decision list repo` has D-1 to D-10, all decided; D-8 A and D-10 A apply. Facts below were read on main at `3915e00`
(0.8.0's release commit `016c5f1`, its merge and an AGENTS.md lessons commit; `tests/` is identical), with the working
tree's uncommitted roadmap-1-0, backlog and repo decisions edits that add `## v0.8.1` and repo D-10. Line numbers are
`3915e00`'s.

## Open questions

None open. D-2 (raised here, decided 2026-12-15, A): `health_key_refs` empties the cache for every failing key but
prints no line for TASK_SIZE_NOTE, whose own check already reports it; the locked `tests/test-lean-keys-r1-0-8-0.sh:49-59`
wants exactly one line naming that key. The planner's prototype of A on a scratch copy of HEAD: 46/46. T4 is written
for A.

Nothing here needs a production action: syncing into a kit, reinstalling, tagging, pushing and
the PR are the user's (R27).

**Settled by the spec, the code or a precedent (noted so nobody asks again):**
- *Sizes: tasks.md says S for T1-T6, counting the code. This plan counts the new test file too, as core-0-6-1 did,*
  so T1-T6 are M (code 1-40 lines each; each new test 60-150 lines, against 0.8.0's new test files of 63-334). Nothing
  is split: one fix, one new test file, one owner.
- *`bin/moab`'s record line is file line 11*, the 10th line `--help` prints (`sed -n 2,24p`). It's 103 characters;
  with `--why <text>|--why-file <f>` it is 119, inside the files' 120. Line 24 stays `# Exit: …` (T3's verify).
- *REL-0.8.1's roadmap row has no `(B-<n>)`*, so its tick (R23) puts `: core 0.8.1, core-0-8-1` at the end of the row.
  The six K rows get it just before ` (B-<n>)`, as v0.8.0's 14 rows did. `tests/test-backlog-seed.sh` reads B-ids only
  under `## v0.8.0`, `## v0.9.0`, `## v0.10.0`, `## v1.0.0` and `## v1.x` (`:183-232`), and checks every heading for
  a duplicate B-id: the K rows' six B-ids appear nowhere else.
- *The roadmap's K-14 and K-17 rows say "your edit of … render sums first" and K-17 says "5 minutes".* The approved
  spec supersedes both: the user's edit comes after the template text is final (R18, T7), and the bound is the Bash
  tool's 600000 ms timeout (R15, design "K-17"). The rows keep their text (R23).
- *The installed core runs this release's own process.* `kit-status`, `hawthorne`, `moab` and `agent-verify` on PATH
  are the installed 0.8.0. So `--check`'s B-85 mismatches, the B-123 refusals and B-95's hang can still happen while
  0.8.1 is built; the CLAUDE.local.md lessons on them hold until the user installs 0.8.1 (Needs attention 9).
- *T2's lookup order is R5's: the `--ship` branch, then `<prefix><slug>`, the tree, the base.* design.md "K-13" says
  the third argument "replaces" `$PREFIX$1` in the first lookup, which would skip `ship/<slug>` when `--ship` is given;
  R5 and design.md's own failure mode ("falls through to `ship/<slug>`, the tree and the base") keep it. The
  requirement wins; T2's test pins the four-step order.
- *M1 is met by this plan:* the spec is approved and D-1 answered. No task is on M1's path; T1-T8 are on M2's.
- *No e2e task.* `kit-info slots e2e` gives the kit's Playwright slot (UI journeys, HTTP endpoints). This spec changes
  command-line tools, a hook and agent text; each new test drives `$CORE/bin/*` and `$CORE/hooks/*` on scratch repos.
- *No formal model* (design "Formal model"): `--check` and init read state; the gate's decision doesn't change.

## Needs attention

1. **By day, in this order, before any task:**
   1. The lead commits, on main: the spec (`docs/specs/core-0-8-1/`, this plan included) and the uncommitted
      roadmap-1-0 (`## v0.8.1`), backlog (`specced core-0-8-1`) and repo `decisions.md` (D-10) edits, named paths only.
      The installed Hawthorne reads plan.md from `ship/<slug>` or main (B-107 is what T2 fixes, not yet installed).
   2. (Done 2026-12-15: D-2 filed and answered A.)
   3. The lead cuts `ship/core-0-8-1` from main.
2. **The render tests are red on the ship branch between T3/T6 and T7.** Once T3 or T6 merges, the six locked tests
   that compare every source's render to `tests/fixtures/render-0.4.0.sha256` fail on those sources until the user's T7
   commit (Locked-file pre-scan, below). So: merge T1, T2, T4 and T5 first; then T3 and T6; then T7 at once. T3's and
   T6's verify lines leave the six out. No `agent-verify fast` or `full` on the ship branch counts between T3's merge
   and T7's commit; a `fast` the ship skill runs there is expected to fail on exactly those files (read its log).
3. **T7 is the user's, from the lead's action script, after T3 and T6 are final.** A review fix round that touches
   `skills/moab/SKILL.md`, `agents/reviewer.md`, `skills/decide/SKILL.md` or `skills/formal-model/SKILL.md` after T7
   moves the sums again: the lead writes a second script and the user commits it before `full`. To avoid that, the
   review (T8) reads those four sources' text first and its fix round settles them before anything else.
4. **T2's warning goes to stderr of `hawthorne init` and so of `moab prep`.** Locked tests run init through
   `run`/`hw` (stdout and stderr in `$out`) and use `code`/`has` on it; the planner found none comparing init's whole
   output exactly (`grep` over `tests/test-hawthorne*.sh`, `test-contract*.sh`, `test-moab*.sh`). Only 16 of those
   files write a `verify:` line, so the warning appears in many of their runs. T2 runs every `tests/test-hawthorne*.sh`,
   `test-contract.sh`, `test-contract-fold.sh` and `test-moab.sh` (slow) before committing. A locked test that breaks
   on the line stops T2 and is reported, never worked around.
5. **T5 touches a hook: +1 review** (AGENTS.md, R24). The branch review (T8) counts as the hook's review; a fix round
   touching `hooks/kit-require-verify.sh` gets its own review of that fix diff before release-check. Every fix round's
   brief names its findings and forbids changes beyond them (AGENTS.md "A fix round's brief forbids changes beyond the
   findings it names").
6. **R17's backlog entry is the lead's, on main, once T6 merges** (kind follow-up, target v0.9.0, the stdin-free
   default: codex 0.172.0 appends piped stdin to the prompt and has no flag to skip it, so the lasting fix changes the
   default or the kit's sandbox exclusion, which a patch can't). Text through `--text-file` (it names a command the
   guard may read). Backlog ids come from the branch checked out: file it on main.
7. **Long runs in the background, one at a time per checkout:** `agent-verify fast` (~15 min here), `full`,
   `tools/release-check.sh` (its sync runs the release's whole `tests/run.sh`, ~30 min), `tests/test-moab.sh` and
   `tests/test-lean-keys-0-8-0.sh` (~2 min). Never `full` beside release-check: the timing tests slow under load.
8. **The reviewer writes to the main checkout's absolute `.agent/review/` path,** or runs without worktree isolation
   (CLAUDE.local.md, core-0-8-0). Its line 1 is `approve`, `fix-needed` or `spec-question`, or `--check` reports a
   mismatch. If its Codex second opinion prints only "Reading additional input from stdin..." for 5 minutes, stop it
   and write `Codex second opinion: NOT RUN` with the reason (B-95 isn't installed yet).
9. **The user's step after 0.8.1 is installed:** CLAUDE.local.md's lessons on B-95 (`:39`), B-85 (`:50`) and B-123
   (`:55`) become obsolete. It isn't tracked, so no task edits it; the lead names it in the hand-off.

## How the plan is built

- **One package.** `agent-verify paths` shows one root and no package graph. `fast` is `tests/run.sh`: every
  `tests/test-*.sh`, then shellcheck 0.11 (~15 min here).
- **Verify lines** are the task's new test file plus the named locked tests, run with `bash`, in one backticked
  command, straight under each `### Tn` heading (`hw_plan_verifies`, `lib/hawthorne/run.sh:315-328`). The locked part
  of each took 37-161 s on `3915e00` (the planner's timing run, Estimate). `agent-verify fast` runs once per merge wave
  in the background, never as a task's verify. `full` is the lead's, after T7 (T8).
- **Tests first, inside each id** (core-0-6-1's folded ids): the test-writer writes only the task's new test file and
  commits `test(Tn): …`; the implementer fast-forwards to it (`git merge --ff-only <its branch>`), writes only the code
  files and commits `feat(Tn): …` (`kit-status --check` reads those subjects). The new test fails before the code and
  passes after. A wrong test goes back as a new file: once committed, a test is locked (AGENTS.md D-1, R45).
- **Parallel waves** (owned files are disjoint):
  - wave 1: T1, T2, T4, T5 (any order; T4's implementer after D-2);
  - wave 2: T3, T6;
  - wave 3: T7 (the user), then `fast` on the branch;
  - wave 4: T8 (release files, `full`, review and fix rounds, `full` again, release-check, make-release);
  - after the user merges: T9 (the lead, on main).
- **A Hawthorne run** can take T1-T6 (`--only core-0-8-1=T1,T2,T3,T4,T5,T6`); T7 needs the user and T9 the merge, so a
  run stops there, and T8 is by day.
- **Frozen here:** every existing `tests/` file (test files, `lib.sh`, `run.sh`, `stub-claude.sh`, fixtures; the one
  exception is T7's fixture edit, the user's), both mocks (additions only; none expected), `lib/adapter.sh`, ADAPTER.md,
  `hooks/kit-hooks.json`, every guard (`hooks/kit-guard-*.sh`, `lib/kit-rules.sh`, `lib/hawthorne/policy.sh`), the
  installer, `templates/`, `lib/hawthorne/overlay.sh`. A task that needs a file it doesn't own stops and reports it.
- **Rules for every new test file (R28, AGENTS.md Traps):** mode 100755 before its first commit (`git ls-files -s`);
  `shellcheck -x -S style` clean from the repo root under 0.11 (SC2329, SC2154 after `printf -v`); no run of twelve
  digits (`touch -d @<epoch>`); email addresses only at the reserved example domains; `tests/test-clean.sh` passes.
  It sources `tests/lib.sh`, calls the core by path (`$CORE/bin/…`, `$CORE/hooks/…`), works on scratch repos under
  `$WORK` on both mocks (`tests/mocks/web`, `tests/mocks/workspace`) where the fix applies to both, needs no git
  history of this repo, and skips with `# SKIP` where it would read `docs/specs`. Capture first, then grep (never
  `cmd | grep -q` under pipefail); no `while … done < <(cmd)` where empty would pass. Synthetic data only.
- **In the agents' own commands:** one git command per Bash call; commit named paths only, never `-A` or `.`
  (bind-mounted placeholders at the root); commit before reporting; never resume a subagent with `SendMessage`. Text
  naming an env file, a `.kit/` path, a cloud provider or the user's Moab verbs goes through the file tools.

## Locked-file pre-scan

**The only locked edit is T7:** `tests/fixtures/render-0.4.0.sha256`, 8 sums replaced and 1 header line added (R18).
No adapter key is added, so `tests/fixtures/kit-info-defaults.tsv` and `kit-info-full.tsv` don't move (R22), and no
mock line changes. Recounted on `3915e00`:
- The fixture has 43 lines: 15 header comments and 28 sums (14 sources × 2 mocks). The 8 that move:
  `{web,workspace}/agents/reviewer.md`, `{web,workspace}/skills/decide/SKILL.md`,
  `{web,workspace}/skills/formal-model/SKILL.md` (T6) and `{web,workspace}/skills/moab/SKILL.md` (T3). Both mocks
  render the three second-opinion sources' new lines: the web mock sets `SECOND_OPINION_CMD` and `_ASK_CMD` to the
  defaults, the workspace mock leaves them at the defaults, so `{{?SECOND_OPINION_*}}` holds on both. Step 7 of the
  moab skill is unconditional. After T7: 44 lines, 16 comments, 28 sums.
- **Nine test files on HEAD read the fixture** (`grep -l render-0.4.0 tests/*.sh`), not design.md's four:
  - six compare every source on both mocks, so each reads all 8 moved sums: `test-pipeline-isolation.sh`,
    `test-kit-info-render-stack.sh` (also counts non-comment lines against sources × mocks: 28, unchanged),
    `test-pipeline-places-review-r1.sh`, `test-pipeline-places-review-s4-r2.sh`, `test-pipeline-specs-untracked.sh`,
    `test-pipeline-notes-file.sh`;
  - three read sums that don't move: `test-pipeline-ship-handoff.sh` and `test-skill-ship-default.sh` (ship),
    `test-hawthorne-fold-report.sh` (hawthorne).
  Every reader skips `#` lines or matches a sum line by its name, so the new header line is invisible to all nine
  (it must not hold the word `overstreet`, which `test-skill-ship-default.sh` refuses anywhere in the file).
  The count holds: 8 sums and 1 header line, and no other line. T7's lead recounts against every test file on the
  branch's HEAD then, the six new ones included (none of them should read the fixture).
- What each task must keep passing (locked, unchanged), besides its own new file:
  - T1: every `tests/test-status-*.sh` (34), `test-pipeline-ship.sh`, `test-pipeline-isolation.sh`,
    `test-kit-common.sh`, `test-backlog-seed.sh`, `test-enable-personal-review-r1.sh` (all call `--check`);
  - T2: every `tests/test-hawthorne*.sh`, `test-contract.sh`, `test-contract-fold.sh`, `test-moab.sh`,
    `test-moab-checkin-backlog.sh` (Needs attention 4);
  - T3: `test-moab.sh` (`--why` at `:256-257`, its printed line pinned), `test-moab-checkin-backlog.sh`,
    `test-steps-docs.sh` (renders the moab skill and lints its step lists), `test-steps-report.sh`,
    `test-lean-keys-0-8-0.sh` (reads the moab source); the render readers wait for T7;
  - T4: `test-kit-info.sh`, `test-lean-keys-r1-0-8-0.sh` (D-2), `test-review-keys-0-8-0.sh` (health FAILs per second
    opinion key), every `tests/test-kit-info*.sh`, `test-kit-health-precommit.sh`, `test-kit-hooks-health.sh`,
    `test-slots.sh` (sourcing reads no key);
  - T5: `test-kit-stop-gate.sh` (`:229-230` pin the Run line and the last line), `test-kit-fail-closed.sh`,
    `test-kit-stamp-trusted.sh`, `test-kit-review-fixes.sh`, `test-verify-gate.sh`, the three
    `test-stamp-trust-review-s2*.sh`, `test-kit-hooks-health.sh`, `test-install-hooks.sh`;
  - T6: `test-review-keys-0-8-0.sh`, `test-pipeline-agents.sh`, `test-hawthorne-second-opinion-0-8-0.sh` (R16),
    `test-pipeline-review.sh`, `test-pipeline.sh`, `test-steps-docs.sh`, `test-install-check.sh`,
    `test-lean-keys-0-8-0.sh`; the render readers wait for T7;
  - T8: `test-release-files.sh`, `test-migration.sh`, `test-kit-info.sh`, `test-clean.sh`, `test-backlog-seed.sh`,
    `test-lean-keys-0-8-0.sh` (counts the `SECOND_OPINION_CMD` MIGRATION row: must stay one), and `full`.
- Every file named above that the planner timed passed on `3915e00` (each alone; times in the Estimate).

## Tasks

### T1: `kit-status --check` finds a stage's ship branch (K-12, B-85; tasks.md T1)
- verify: `bash tests/test-status-check-run-ship-0-8-1.sh && bash tests/test-status-check-workspace.sh && bash tests/test-status-check-workspace-owns.sh && bash tests/test-status-spec-shapes.sh && bash tests/test-status-review-r1-0-7-0.sh && bash tests/test-pipeline-ship.sh`
- goal: `--check` takes the ship branch from the newest Hawthorne run file naming the slug when `<prefix><slug>` doesn't
  exist, uses it in every ship-branch check and message, and fills `{branch}` with it; byte-identical otherwise
- requirements: R1, R2, R3, R4, R28
- size: M (`check.sh` ~25 lines, `store.sh` ~5; the test ~130)
- milestones: M2
- owns:
  - tests (test-writer): `tests/test-status-check-run-ship-0-8-1.sh` (new), on scratch repos with run files written by
    the test under `.agent/hawthorne/` (synthetic JSON, as `lib/hawthorne/run.sh` writes `specs[].slug` and `.ship`):
    - R1: no `ship/<slug>`, a run file naming the slug with `ship: ship/c-s2-<slug>` that exists: the phase checks pass
      on it, no "doesn't exist" mismatch; two run files naming it, the newer `created` wins; a damaged run file (not
      JSON) is skipped, `--check` doesn't fail on it; `ship/<slug>` existing wins over any run file;
    - R2: task evidence by `feat(T1)` on the stage branch; "commits that aren't on the base" and "already on the base"
      name the stage branch; after the branch is deleted, "… is gone" names it; a workspace (both mocks) uses it;
    - R3: REVIEW_PATHS and EVIDENCE_PATHS `{branch}` filled with the stage branch; no "evidence is at" note then;
    - [PROPERTY] R4: for a spec no run file names, output and exit equal those with no `.agent/hawthorne/` at all, over
      the phases the existing status tests cover; `kit-status <slug>` and the decision log read as before.
  - code (implementer), design "K-12":
    - `lib/status/check.sh`: `ship_of <slug>` (has_branch first, then the run files listed with `find … -print0` and
      read with one `jq -s` on stdin, then `<prefix><slug>`); `task_evidence` (`:16-31`), `check_branches_ws`
      (`:40-64`), `check_tasks`' messages (`:78-80`) and `check_phase` (`:129-173`) read it; the evidence note
      (`:161-162`) is skipped for a run's branch. `check_verify` (`:221-226`) keeps `<prefix><slug>`: R2 doesn't
      list it;
    - `lib/status/store.sh`: `path_of` (`:130`) takes an optional branch for `{branch}`, default `$PREFIX$2`;
      `review_path`/`evidence_path` callers outside `--check` unchanged.
- deps: none
- before committing: the T1 list in the pre-scan (every `tests/test-status-*.sh` in the background, about 5 minutes).
- risk: medium. `store.sh` is sourced by every `kit-status` command (shared); R4 holds by trying `<prefix><slug>` first
  and by `path_of`'s default.

### T2: Hawthorne init reads the run's own ship branch, and warns on a task with no verify (K-13, B-107; tasks.md T2)
- verify: `bash tests/test-hawthorne-init-ship-plan-0-8-1.sh && bash tests/test-hawthorne-plan-verifies.sh && bash tests/test-hawthorne-init-blocked.sh && bash tests/test-hawthorne-init-unmerged-done.sh && bash tests/test-hawthorne-ship-base-sha.sh && bash tests/test-contract.sh`
- goal: with `--ship <slug>=<branch>`, plan.md's verify lines come from that branch first, then 0.8.0's order; init
  warns once per spec on stderr naming the tasks with no verify and where plan.md was read, exit unchanged
- requirements: R5, R6, R7, R28
- size: M (`run.sh` ~20 lines, AGENTS.md ~3; the test ~110)
- milestones: M2
- owns:
  - tests (test-writer): `tests/test-hawthorne-init-ship-plan-0-8-1.sh` (new), both mocks:
    - R5: plan.md committed only on a stage branch named by `--ship`: the run's tasks get its verify commands and the
      overlay its allow rules; different plans on the stage branch, `ship/<slug>` and main: the stage branch wins;
      a stage branch without plan.md: `ship/<slug>`'s; `--ship` naming a branch that doesn't exist: 0.8.0's order
      (`ship/<slug>`, tree, base); no `--ship`: as 0.8.0;
    - R6: a task with no verify line: one stderr line naming the spec, the task ids and the branch read, exit 0, the
      run file written; every task with a verify: no such line; stdout unchanged;
    - `hw_plan_verifies` with two arguments prints as before (`cmd_questions`).
  - code (implementer), design "K-13":
    - `lib/hawthorne/run.sh`: `hw_spec_cat` (`:154-160`) and `hw_plan_verifies` (`:315-328`) take an optional ship
      branch; `cmd_init`'s call (`:417`) passes `ships[slug]`; the warning after the run file is written;
    - `AGENTS.md`: the Moab lesson at `:134-137` says init now reads the stage branch, and keeps that a stage's plan and
      decisions are committed on main before prep (the preflight merge conflict on `backlog.md`). Nothing else.
- deps: none
- before committing: the T2 list in the pre-scan, `test-moab.sh` in the background (Needs attention 4).
- risk: medium. Run init feeds the overlay's verify allow rules the user approves; the rules' shape doesn't change,
  only which branch they're read from, and only when the user named it.

### T3: `moab checkin --record --why-file <f>` (K-14, B-123; tasks.md T3)
- verify: `bash tests/test-moab-why-file-0-8-1.sh && bash tests/test-moab-checkin-backlog.sh && bash tests/test-steps-docs.sh && bash tests/test-steps-report.sh && test "$(bin/moab --help | wc -l)" = 23 && sed -n 24p bin/moab | grep -q '^# Exit: '`
- goal: the record step takes its reason from a file, so a reason holding punctuation never meets the shell guard;
  the header, the record hint and the skill's step 7 name it
- requirements: R8, R9, R10, R28 (repo D-10 A)
- size: M (`checkin.sh` ~15 lines, `bin/moab` 1, the skill ~3; the test ~90)
- milestones: M2
- owns:
  - tests (test-writer): `tests/test-moab-why-file-0-8-1.sh` (new), on a scratch campaign as
    `test-moab-checkin-backlog.sh` sets one up (`MOAB_NOW`), with the reason files written by the test:
    - R8: a file holding `S2 parked; (a) at noon, then merged` records it: the printed line, `campaign.json`'s
      `checkins[-1].why` and the check-in record equal `--why`'s with the same text; trailing newlines dropped;
    - R9: both flags; a missing file; an unreadable one (mode 000, skipped as root); empty; spaces only; two lines:
      each exits 2 with a message, and `campaign.json` is byte-identical after;
    - R10: `--help` prints 23 lines naming `--why-file <f>`; the record hint names both flags; the moab skill's step 7
      names `--why-file <f>` and the Write tool, rendered on both mocks with no `{{`.
  - code (implementer), design "K-14":
    - `lib/moab/checkin.sh`: `mb_checkin_record` (`:113-132`) parses `--why-file`, then R9's refusals, then the
      existing path; the usage (`:37`) and hint (`:110`) name both flags;
    - `bin/moab`: line 11 only, `--why <text>|--why-file <f>` (Settled);
    - `skills/moab/SKILL.md`: step 7 (`:97-99`) names `--why-file <f>`, written with the Write tool to
      `.agent/tmp/why.md` for a reason holding punctuation.
- deps: none (merge after T1, T2, T4, T5: Needs attention 2)
- before committing: the T3 list in the pre-scan; `test-moab.sh` in the background. The six render readers fail on
  `{web,workspace}/skills/moab/SKILL.md` until T7, and only there: the implementer reports the two computed lines
  (`SHOW_SUMS=1 bash tests/test-pipeline-isolation.sh`) for the lead.
- risk: low. A new flag beside an unchanged one; the guard is untouched (the file's text never reaches a command line).

### T4: `kit-info health` never aborts on an unknown key (K-15, B-108; tasks.md T4)
- verify: `bash tests/test-kit-info-health-key-refs-0-8-1.sh && bash tests/test-kit-info.sh && bash tests/test-lean-keys-r1-0-8-0.sh && bash tests/test-review-keys-0-8-0.sh && bash tests/test-kit-info-config-trust.sh`
- goal: a value or default naming a missing key, or a key referring to itself, gives one FAIL line per key naming it and
  the cause, and health goes on to every later check and its summary, exit 1
- requirements: R11, R12, R28 (D-2)
- size: M (`bin/kit-info` ~15 lines; the test ~100)
- milestones: M2
- owns:
  - tests (test-writer): `tests/test-kit-info-health-key-refs-0-8-1.sh` (new), on scratch copies of both mocks' kits
    outside any repo, the tools stubbed as `test-lean-keys-r1-0-8-0.sh` does:
    - [PROPERTY] R12: for every key in `kit-info`'s table, `K={{NOT_A_KEY}}` appended: exit 1, a `FAIL` line naming K,
      no "unbound variable", never exit 2; and the same for `K={{K}}` (refers to itself);
    - R11: health reaches its summary line in each case; a key whose default follows a failing key (VERIFY_BIN after
      VERIFY_CMD, ENABLE_HINT after ENABLE_MARKER) is named too;
    - both mocks as committed: output identical to the output with no failing key (no new line).
  - code (implementer), design "K-15" with D-2's answer: `bin/kit-info`, `health_key_refs` called first in
    `cmd_health` (`:580`); under D-2 A it empties `KA_CACHE` for each failing key and prints no line for
    TASK_SIZE_NOTE, whose `health_task_size` (`:871-884`) reports it. Nothing else in the file.
- deps: none for the test-writer; D-2 answered for the implementer
- before committing: the T4 list in the pre-scan (every `tests/test-kit-info*.sh` in the background).
- risk: low. Health only reads; a failing key now gets a FAIL where it aborted.

### T5: The SubagentStop line for lead-owned verify (K-16, B-116, D-1 A; tasks.md T5)
- verify: `bash tests/test-kit-stop-gate-lead-verify-0-8-1.sh && bash tests/test-kit-stop-gate.sh && bash tests/test-kit-fail-closed.sh && bash tests/test-kit-stamp-trusted.sh && bash tests/test-kit-review-fixes.sh`
- goal: when the gate blocks a SubagentStop, one more line before the last tells a subagent whose brief gives verify to
  the lead to say so and stop; what the gate blocks and passes is unchanged, and Stop's message is byte-identical
- requirements: R13, R14, R28 (D-1 A)
- size: M (the hook 1-3 lines; the test ~70)
- milestones: M2
- owns:
  - tests (test-writer): `tests/test-kit-stop-gate-lead-verify-0-8-1.sh` (new), both mocks, payloads as
    `test-kit-stop-gate.sh` builds them:
    - R13: a blocked SubagentStop's stderr holds every 0.8.0 line in order, the new line second to last, the
      "Fix failures …" line last; with `VERIFY_STAMP_TRUSTED` set, after the trusted-stamp line;
    - R14: Stop's stderr byte-identical to a core copy without the change (made from `$CORE` under `$WORK`, the hook's
      one line removed by the test); [PROPERTY] over the event, stamp and background-task inputs of the locked gate
      test, every exit code equals the copy's; bad JSON and a missing field still exit 2;
    - `stop_hook_active: true` on the second SubagentStop still passes.
  - code (implementer), design "K-16": `hooks/kit-require-verify.sh`, one `echo` between `:67` and `:68`, only when
    `.hook_event_name` is `SubagentStop`, read with `jq -r` from the input already parsed. No other change.
- deps: none
- before committing: the T5 list in the pre-scan.
- risk: high. A Stop hook every subagent meets; the decision mustn't move. +1 review (Needs attention 5).

### T6: The bounded second opinion (K-17, B-95; tasks.md T6)
- verify: `bash tests/test-second-opinion-timeout-0-8-1.sh && bash tests/test-review-keys-0-8-0.sh && bash tests/test-pipeline-agents.sh && bash tests/test-hawthorne-second-opinion-0-8-0.sh && bash tests/test-pipeline-review.sh && bash tests/test-steps-docs.sh`
- goal: the reviewer, /decide and /formal-model say to run the second opinion in the foreground with the Bash tool's
  `timeout` at 600000 ms, and a run the timeout ends is `NOT RUN (no result after 10 minutes)`, never retried
- requirements: R15, R16, R17 (the lead's entry), R28
- size: M (two new lines in each of three sources; the test ~80)
- milestones: M2
- owns:
  - tests (test-writer): `tests/test-second-opinion-timeout-0-8-1.sh` (new), rendering each source on both mocks:
    - R15: the reviewer's step 5, /decide's step 3 and /formal-model's audit each hold `600000` and
      `Codex second opinion: NOT RUN (no result after 10 minutes)` and "don't retry"; with `SECOND_OPINION_CMD`
      (reviewer) or `SECOND_OPINION_ASK_CMD` (decide, formal-model) empty, none of it renders; with
      `SECOND_OPINION_NAME=Other`, the line names Other;
    - R16: the sources' existing `{{?SECOND_OPINION_*}}` lines are byte-identical to `016c5f1`'s as the test copies
      them in (no git history needed); `lib/adapter.sh`'s two defaults and ADAPTER.md's two rows unchanged.
  - code (implementer), design "K-17": `agents/reviewer.md` (after `:29`), `skills/decide/SKILL.md` (after `:41`),
    `skills/formal-model/SKILL.md` (after `:26`): the new lines, each inside its `{{?SECOND_OPINION_CMD}}` or
    `{{?SECOND_OPINION_ASK_CMD}}` prefix. No existing line changes.
- deps: none (merge after T1, T2, T4, T5: Needs attention 2)
- before committing: the T6 list in the pre-scan. The six render readers fail on the six sums until T7, and only
  there: the implementer reports the six computed lines for the lead.
- risk: low. Agent text; R16's lines and the keys don't change.

### T7: The user's locked edit: 8 render sums and a header line (R18; tasks.md T7)
- verify: `bash tests/test-pipeline-isolation.sh && bash tests/test-kit-info-render-stack.sh && bash tests/test-pipeline-places-review-r1.sh && bash tests/test-pipeline-places-review-s4-r2.sh && bash tests/test-pipeline-specs-untracked.sh && bash tests/test-pipeline-notes-file.sh && bash tests/test-pipeline-ship-handoff.sh && bash tests/test-hawthorne-fold-report.sh && bash tests/test-skill-ship-default.sh`
- goal: the fixture names the reviewer, decide, formal-model and moab renders as T3 and T6 left them, so the nine
  readers pass, committed `test(T7): …` by the user
- requirements: R18, R28
- size: S (9 lines)
- milestones: M2
- owns: `tests/fixtures/render-0.4.0.sha256` (the user's). The lead's `.agent/actions/20-core-0-8-1-render-sums.sh`
  (the next free number; ignored, not committed).
- how: once T3 and T6 are merged into `ship/core-0-8-1` and the review hasn't asked to change their text (Needs
  attention 3), the lead, in the main checkout on the ship branch:
  1. `SHOW_SUMS=1 bash tests/test-pipeline-isolation.sh`, and takes the 8 computed lines (the recipe in the fixture's
     header: plain copies of each mock's `kit/`, a scratch directory outside any repo, `$WORK` and `$CORE` replaced);
  2. recounts the fixture's readers on the branch's HEAD (`grep -l render-0.4.0 tests/*.sh`: 9 on `3915e00`, none of
     the six new files expected) and checks the count still holds: 8 sums, 1 header line;
  3. writes the action script with the file tools: it checks the branch is `ship/core-0-8-1` and the tree is clean,
     replaces exactly those 8 lines, adds after the last header line `# core-0-8-1 T3 and T6 added --why-file to the
     moab skill (B-123) and the second opinion's 10-minute bound to the reviewer, decide and formal-model sources
     (B-95), so those eight sums are updated.`, runs the nine readers, and commits only that file:
     `test(T7): render sums for the moab, reviewer, decide and formal-model sources (core-0-8-1, by the user)`;
  4. gives the user the step (Copy-ready steps), then records `kit-status set core-0-8-1 task T7 done --owner user`.
- tests: the nine committed readers are the check. No test-writer.
- deps: T3, T6
- risk: low. One locked fixture, sums only; the readers catch a wrong or missing line.

### T8: Release 0.8.1: files, review, release-check, tarball (REL-0.8.1; tasks.md T8)
- verify: `bash tests/test-release-files.sh && bash tests/test-migration.sh && bash tests/test-kit-info.sh && bash tests/test-clean.sh && bash tests/test-backlog-seed.sh && bash tests/test-lean-keys-0-8-0.sh && grep -q "^release-check: PASS 0\.8\.1 (.*, sha256 $(cut -d' ' -f1 dist/agent-kit-core-0.8.1.tar.gz.sha256))" .agent/tmp/release-check-0.8.1.log && (cd dist && sha256sum -c agent-kit-core-0.8.1.tar.gz.sha256) && test "$(tar -xzOf dist/agent-kit-core-0.8.1.tar.gz agent-kit-core-0.8.1/VERSION)" = 0.8.1`
- goal: the repo describes 0.8.1, the branch is reviewed with the second opinion and fixed, release-check passes on its
  head and make-release builds the tarball once from it
- requirements: R19, R20, R21, R22, R23, R24, R25, R27, R28
- size: M (VERSION 1, CHANGELOG ~50, MIGRATION ~30, roadmap 7 lines)
- milestones: M2
- owns: `VERSION`; `CHANGELOG.md` (only the new entry above `## 0.8.0 (2026-12-14)` at `:3`); `MIGRATION.md` (only
  `## 0.8.0 to 0.8.1`, after `## 0.7.0 to 0.8.0`, the last section, `:627`); `docs/specs/roadmap-1-0/tasks.md` (the
  seven `## v0.8.1` rows only). Fix rounds own the files of the findings they name, nothing else. Review files under
  the main checkout's `.agent/review/`; `.agent/tmp/release-check-0.8.1.log`; `dist/` (ignored).
- steps, in the main checkout on `ship/core-0-8-1`, clean tree:
  1. After T7: `agent-verify full`, in the background; a FAIL stops here.
  2. One commit, `release: 0.8.1 (VERSION, CHANGELOG, MIGRATION 0.8.0 to 0.8.1)`:
     - CHANGELOG `## 0.8.1 (<date -u +%F at the commit>)`, no `## Unreleased`: the patch paragraph (no adapter key, no
       default changed, no adapter.sh function; one new flag, `--why-file`, repo D-10 A); one bullet per entry naming
       its B-id and row (K-12 … K-17); `Tests:` listing exactly `git diff --name-only 016c5f1 HEAD -- tests/` (the six
       new files and the fixture) and naming T7 as the user's locked edit; `**Known limits**` (at least R17's: a
       hanging second opinion now costs up to 10 minutes, and the stdin-free default waits for v0.9.0; D-1 B not
       taken).
     - MIGRATION `## 0.8.0 to 0.8.1`, lists and step blocks only: the sync step with the 0.8.1 tarball and the
       reinstall step (one command per fence, as 0.7.0 to 0.8.0's); "no new keys, no changed defaults"; the
       re-approval line, read now (below); the behaviour changes in brief (`--check` on stage branches, init's
       warning and branch order, `--why-file`, health's FAIL lines, the SubagentStop line, the second-opinion bound).
       Never a second line holding ``| `SECOND_OPINION_CMD` (0.8.0) |``, no kit's name.
     - The re-approval line: `hw_approval_hash` (`lib/hawthorne/overlay.sh:364-368`) hashes the overlay and the run
       file's tasks, budget, retries, max_usd, delegation and, for a campaign, `specs[].ship`/`from`. On `3915e00`,
       `git diff 016c5f1 -- lib/hawthorne/overlay.sh templates/` is empty and T2 changes none of those fields for a run
       already prepared. Re-run that diff on the branch and `hw_approval_hash`'s lines, and write what was read: a run
       prepared under 0.8.0 stays approved if both still hold.
     - R22: compare `KA_KEYS` (whole `NAME|type|default|description` entries) and `KA_FUNCTIONS` at the branch head
       with `016c5f1`'s, each from a child bash that sources that commit's `lib/adapter.sh` (a `git archive` under
       `$TMPDIR`); `kit-info` with no arguments on both mocks equals the two `kit-info-*.tsv` fixtures. A difference
       stops the task with a brief.
  3. A second commit, `docs(core-0-8-1): tick the roadmap's v0.8.1 rows`: `- [x] <row text>: core 0.8.1, core-0-8-1
     (B-<n>)` for K-12 to K-17, and `- [x] <row text>: core 0.8.1, core-0-8-1` for REL-0.8.1 (Settled).
  4. The review of `main...HEAD` (every commit of the branch) with the Codex second opinion: R1-R28, the hook (T5),
     the four template sources (Needs attention 3), every MIGRATION step followed literally. Then one fix round
     (`fix(core-0-8-1): review r1 …`) on the confirmed findings only, and a round-2 review of the fix diff alone; a fix
     touching `hooks/kit-require-verify.sh` gets that round as its own review (+1). If a fix moves a rendered source:
     a new T7 script for the user before step 6.
  5. After every fix round: `git diff --name-only 016c5f1 HEAD -- tests/` again, and the `Tests:` bullet updated.
  6. `agent-verify full` again, in the background, if anything was committed after step 1.
  7. `tools/release-check.sh > .agent/tmp/release-check-0.8.1.log 2>&1`, in the background (~30 min); nothing else
     runs meanwhile.
  8. Only after `release-check: PASS 0.8.1`: `tools/make-release.sh`, once, never `--force`. `dist/` holds no 0.8.1.
  9. The verify line; the tarball's path, commit and sha256 go in the evidence.
- never: tag, push, merge, open a PR, sync into a kit or run `tools/kit-install.sh` for real (R27).
- tests: already committed (the locked files in the verify line; `full` and release-check run `tests/run.sh`). No
  test-writer.
- deps: T1, T2, T3, T4, T5, T6, T7
- risk: medium. Docs and the release: a wrong re-approval line strands a prepared run; a missed test file or behaviour
  misleads every kit that syncs. The review reads all of it.

### T9: The backlog's `done` sets (by the lead on main after the user merges; tasks.md T9)
- verify: `kit-status backlog list --status all --json | jq -e '[.[] | select(.num as $n | [85,95,107,108,116,123] | index($n)) | select(.status | test("^done core 0\\.8\\.1, core-0-8-1"))] | length == 6'`
- goal: B-85, B-107, B-123, B-108, B-116 and B-95 `done "core 0.8.1, core-0-8-1"` (R26)
- requirements: R26
- size: S (6 `kit-status backlog set` lines)
- milestones: none
- owns: `docs/specs/backlog.md`, through `kit-status backlog set` only, on main
- how: `kit-status backlog set B-<n> done "core 0.8.1, core-0-8-1"` for each of the six; then `kit-status set
  core-0-8-1 task T9 done --owner lead`. R17's follow-up entry (Needs attention 6) is filed earlier, once T6 merges.
- tests: none apply; the verify line reads the result.
- deps: T8, and the user's merge of `ship/core-0-8-1`
- risk: low.

## Estimate

An estimate, not a commitment, from the history readable here:
- **core-0-8-0's Hawthorne stages S1-S6** (`.agent/hawthorne/run-*.json`, `started` to `finished` per task): 26 fix
  tasks, each a test-writer, an implementer and `fast`, took 17-55 min, median 33: verify S1 22-55, install S2 17-55,
  ratchet S3 19-47, review S4 20-42, lean S5 21-38, guard S6 20-41 (its night 10 h 57 min with review rounds).
  After the last task, `full`, review, fix round and verifier took 42 min (lean) to 1 h 50 min (verify).
- **release-0-8-0 (S7)**: 4 tasks in 4 h 20 min; its review, fix round, round 2, release-check and make-release
  (T5) took 1 h 42 min.
- **core-0-6-1 and release-0-6-2** ran by day, and their status files record every task within seconds of each other
  (`2026-12-01T18:16`, `2026-12-06T09:19`), so they give no per-task time: not used.
- The planner's timing of the locked tests in the verify lines on `3915e00`, each alone and passing, in seconds:
  T1's 37 (five files, 6-10 each); T2's 99 (`test-contract.sh` 51, `-ship-base-sha` 25); T3's 72 (`test-steps-report`
  45, `-steps-docs` 21); T4's about 50 plus `test-lean-keys-r1-0-8-0.sh` (not timed; 46 checks); T5's 130
  (`test-kit-stamp-trusted` 78); T6's 94; T7's 161 (`test-kit-info-render-stack` 55); T8's about 150 with
  `test-lean-keys-0-8-0.sh` (126 in release-0-8-0's plan), the rest 21. With each new file, every verify line should
  finish in about 3 minutes, inside the 600 s foreground limit. Per-task verify here skips `fast`, so a fix task
  should take less than 0.8.0's median.

| step | points | estimate |
|---|---|---|
| T1-T6, six M fix tasks (test-writer, implementer, verify line, locked lists in the background) | 12 | 2 h 30 - 4 h |
| `fast` after wave 1 (background, while wave 2 runs) | - | 15-25 min |
| T7: lead's render and script; the user's run and commit | 1 | 20-30 min + the user's turn |
| T8: `full`, release files and ticks | 2 | 1 h - 1 h 30 |
| T8: review with Codex, fix round, round 2 (+1 for a hook fix), `full` again | - | 1 h 30 - 2 h 30 |
| T8: release-check in the background, then make-release | - | 35-45 min |
| T9 (after the merge) | 1 | 10 min |
| **total** | **16** | **about 6 h 30 - 10 h of agent time**, plus the user's turns (D-2, T7, the merge) |

`kit-status core-0-8-1` gives its own forecast from 190 tasks finished over the last 28 days (16.9 points a day,
tasks only, not review or release): M2 on 2026-12-16, on track. The target holds if D-2 is answered and wave 1
starts on 2026-12-15. What would move it: a fix round on the hook needing a third review (AGENTS.md budgets one more
per guard or hook review), or a template fix after T7 (a second user commit of the sums).

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | M | - | M2 | kit-status --check finds a stage's ship branch from the run file (K-12, B-85) |
| T2 | M | - | M2 | Hawthorne init reads plan.md from the run's --ship branch and warns on a missing verify (K-13, B-107) |
| T3 | M | - | M2 | moab checkin --record --why-file, header, hint and skill step 7 (K-14, B-123) |
| T4 | M | - | M2 | kit-info health FAILs an unknown or self-referring key instead of aborting (K-15, B-108; D-2) |
| T5 | M | - | M2 | SubagentStop message line for lead-owned verify, the gate unchanged (K-16, B-116, D-1 A; +1 review) |
| T6 | M | - | M2 | Second opinion bounded by the Bash timeout, NOT RUN, no retry, in three sources (K-17, B-95) |
| T7 | S | T3,T6 | M2 | The user's locked edit: 8 render sums and a header line in render-0.4.0.sha256 |
| T8 | M | T1,T2,T3,T4,T5,T6,T7 | M2 | Release 0.8.1: VERSION, CHANGELOG, MIGRATION, ticks, review, release-check, tarball |
| T9 | S | T8 | - | The backlog's done sets for the six entries, by the lead on main after the merge |

M2's critical path is T3 or T6 → T7 → T8 (any of T1-T6 is as long as the others). T9 is on no milestone's path.

```mermaid
graph TD
  T1["T1 --check ship branch (M)"] --> T8
  T2["T2 init reads --ship plan (M)"] --> T8
  T4["T4 health key refs (M; D-2)"] --> T8
  T5["T5 SubagentStop line (M; +1 review)"] --> T8
  T3["T3 --why-file (M)"] --> T7["T7 render sums (S; the user)"]
  T6["T6 second opinion bound (M)"] --> T7
  T7 --> T8["T8 release files, review, release-check, tarball (M)"]
  T8 --> T9["T9 backlog done sets (S; lead, after merge)"]
```
