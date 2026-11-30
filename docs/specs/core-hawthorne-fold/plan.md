# core-hawthorne-fold: plan

Stage S6 of the campaign core-0-4-0 (piece f: C-9, as repo D-3 A; shipping in 0.6.0). One unattended Hawthorne run of
at most 8 h, Sunday 2026-11-29 by day, from main at `060f3d2` (S5b merged: 0.5.0), followed tonight by S7.
Inputs: requirements.md (R1-R20, milestones M1-M2), design.md, tasks.md (T1-T8), decisions.md (D-1 A: raw `git rebase`
refused in a run for every kit; D-2 A: refuse a range with a merge), repo D-3 A, campaign.md (S6's exit criteria, Scope
limits, Delegation, Risks) and `moab journal core-0-4-0`. The code was read on main at `060f3d2`; every line reference
below is from there. design.md cites `0fc8911`, before S5; where its line numbers moved, the new ones are under
"Design references".

## Open questions

None. D-1 and D-2 are decided (A and A), nothing here needs a production action, and the plan's own readings below are
inside the campaign's Delegation ("where new code sits", "private helpers", "message wording", "how a finding that only
tightens is fixed"). No brief file is written. They are listed under "Settled" so the reviewer can check them.

**Settled by the spec, the code, a decision or a precedent (noted so nobody asks again):**
- *Folded ids (core-config-trust D-1 A; core-pipeline-places and core-status-people did the same).* tasks.md's
  test-only T1, T3, T5 and T7 are the test-writer steps of T2, T4, T6 and T8, with the same files. Each id gets a
  `test(Tn)` commit, then a `feat(Tn)`. The Task index lists T2, T4, T6 and T8.
- *Which main a review compares with (journal, S5b quirk).* Every review in S6 compares the stage branch with **main at
  `060f3d2`** (S5 and S5b merged, 0.5.0), which is the base sha the run file records at S6's start
  (`.base_sha`). Not 0.4.0 (`0fc8911`), and not design.md's `0fc8911`. If the user merges anything else into main
  before S6's prep, the run file's `base_sha` is the reference, and the reviewer names it.
- *What "fails open against main" means here (campaign Risks: "once nothing loosens against main, spellings become
  recorded known limits").*
  - R12 only tightens: on main a run may `git rebase` anywhere but the base. So a raw-rebase spelling the new entry
    misses (one `HW_GIT` shares with the push entry: a quoted `-C "a b"` path, `/usr/bin/git`, a user's own git alias)
    loosens nothing against main. It is a known limit in release-notes.md, not a fix. Widening `HW_GIT` would change
    other entries, which Delegation parks.
  - The fold is the one relaxation (F-1): main has no fold at all. So any way to make `hawthorne fold` rewrite a commit
    it must not (an earlier night's, a shared one, a pushed one), leave a different tree, or leave the branch anywhere
    but the pre-fold sha after a failure, fails open against main. Each is fixed with a test in a new test file.
- *S6 itself never folds.* The run uses the installed kit's Hawthorne (core 0.3.2, campaign Scope limits), which has no
  `fold` verb and runs in worktree mode. The lead never calls `hawthorne fold`; the tests call `$CORE/bin/hawthorne`
  by path inside `tests/run.sh`, where no guard reads their command lines.
- *Mock values (R16).* `on` changes the hawthorne skill's render, and `tests/fixtures/render-0.4.0.sha256` (read by the
  locked `tests/test-pipeline-isolation.sh`) holds both mocks' default renders. So both mocks get
  `RUN_FOLD_FIXUPS=off`, appended (the default written out, as S4 wrote out `SPECS_TRACKED=yes`), and every test that
  needs `on` appends it in a scratch copy (the last line wins for an `s` key). The sha file doesn't change.
- *The start record (R5) is written whatever `RUN_FOLD_FIXUPS` says,* as R5 reads and release-0-6-0's plan expects
  (its plan.md:61-62). It is a new `starts` object on the spec's entry in the run JSON, keyed by repo (`.` in a single
  repo, `kc_repo_name` in a workspace), each `{branch, sha, at}`. A lookup that fails records nothing for that repo,
  adds a log note, and never fails `task start` (the fold then refuses that repo: fail-closed). Nothing renders it.
- *The order of the per-repo checks (R4, R9),* so a workspace can pick "each repo whose ship branch has a `fixup!` in
  its range" before refusing anything:
  1. the ship branch exists in the repo (in a workspace, a repo without it is skipped; in a single repo, refused);
  2. the repo has a recorded start (else refused);
  3. the start is an ancestor of the ship branch (else refused: *added by the plan*, so `rebase -i <start>` can never
     replay commits from below it);
  4. no subject in `start..ship` starts with `fixup!`: "nothing to fold", exit 0 for that repo, nothing recorded;
  5. HEAD in that repo's main checkout is the ship branch, by `symbolic-ref` (a detached HEAD is refused), and the
     ship branch isn't the repo's base (`hw_base_of` in a workspace, `$BASE` in a repo);
  6. that repo's tree is clean, read as `hw_tree_dirty` reads it (sandbox masks don't count) but for that repo only;
     and no operation is in progress: `rebase-merge`, `rebase-apply`, `MERGE_HEAD`, `CHERRY_PICK_HEAD`, `REVERT_HEAD`,
     `sequencer` or `BISECT_LOG`, each found with `git rev-parse --git-path` (*`REVERT_HEAD`, `sequencer` and
     `BISECT_LOG` added by the plan*);
  7. `git rev-list --merges start..ship` is empty (D-2 A);
  8. no ref holds a commit of the range: `git for-each-ref --contains <oldest commit in range>` over **every** ref
     but `refs/heads/<ship>` (R4's namespaces, plus `refs/notes` or anything else: *widened by the plan*, fail-closed),
     and no worktree's HEAD from `git worktree list --porcelain` other than that repo's main checkout contains it
     (`merge-base --is-ancestor`, so a detached worktree HEAD counts). The oldest commit is enough because the range
     is linear after check 7 (design §2);
  9. subjects: any subject starting `squash!` or `amend!` is refused, and so is one starting `fixup!` with no space
     after it (git won't fold it, so R7 would fail later); each `fixup! <s>` needs exactly one commit in the range,
     older than it, whose subject is exactly `<s>` and doesn't itself start `fixup!`, `squash!` or `amend!` (so a
     nested `fixup! fixup! x`, a target below the start and a target newer than its fixup are refused: *the last
     added by the plan*). Subjects are `git log --format=%s`. If git's todo list reads a subject differently (a
     first paragraph of two lines), R7's after-check still catches it: the fixup stays, and the branch is reset.
- *The rebase (R6).* `GIT_SEQUENCE_EDITOR=: GIT_EDITOR=: git -C <repo> rebase -i --autosquash --no-update-refs <start>`.
  `--no-update-refs` (git 2.38+, so 2.43 has it) keeps a user's `rebase.updateRefs=true` from moving other branches;
  check 8 already refuses those, so it's belt and braces. Nothing else: no `--exec`, `--rebase-merges`, `--no-verify`,
  `-c core.hooksPath` or `--autostash`. The test matches git's argv token by token, so `--no-update-refs` isn't read
  as `--no-verify`.
- *The run lock.* design §2 says the verb runs "under the run lock (`hw_lock`)". It can't hold it across the work:
  `st_update` takes the same lock for each write (`lib/hawthorne/run.sh:92-104`), and a nested `hw_lock` waits 10 s
  and dies (`:71-78`). So `cmd_fold` writes each record through `st_update`, as every other verb does, and holds no
  lock of its own. Only the lead runs it.
- *A reset that doesn't hold (design's failure table).* When `git rebase --abort` or `git reset --hard <pre>` fails,
  or HEAD or the tree still differ after them, `cmd_fold` records the refusal with both shas and then runs `cmd_halt
  other --detail '<repo> <ship> at <sha>, wanted <pre>'` itself, and exits 3. The lead stops on the halt.
- *Exit codes.* 2: refused before any repo is read (`off`, usage, an unknown spec or `--repo`, a linked worktree).
  3: any repo refused, aborted or reset. 0: every repo folded or had nothing to fold. `--repo` takes a repo's name as
  the report prints it (`kc_repo_name`), or `.` in a single repo.
- *The undo step (design §5: "the planner picks one").* `git -C <absolute repo path> branch -f <ship> <before>`, titled
  with the suffix `(optional: only to undo the fold, before you push)`. `branch -f` refuses a branch that's checked out,
  so it can never throw away uncommitted work, where `reset --hard` would. The step's prose says to switch that checkout
  to the base first if git says the branch is checked out.
- *Shas in the report are the short form* (`git rev-parse --short`, unique when the report is written), in the summary
  line and in the undo step; the run JSON keeps the full shas. The morning report goes through `redact_ids`
  (`lib/hawthorne/report.sh:287`), whose built-in rule replaces any run of exactly twelve digits
  (`lib/redact.sh:10`). A full 40-character sha holds one about one time in seventy, which would turn the undo step
  into `[id]`. A short sha is under twelve characters in any repo of under about four million objects. The larger case
  is a known limit in release-notes.md.
- *Where the report puts it (R11).* In the spec's `### <slug>` section of "Morning actions", right after the
  `Evidence:` line and before the kit's push and review steps (an undo comes before pushing), and before the campaign
  stage's early `continue` (`report.sh:139-143`), so a scoped stage shows it too. A refusal is one prose line, no step.
  A spec with no `folds` prints nothing new (R11). The reads are null-safe (`.folds // []`), because locked tests write
  run files by hand (`tests/test-status-handoff.sh`'s `morning_section`).
- *The run Markdown (R10).* `hw_render` adds a `## Folds` section after `## Scope`, only when some spec has a fold or a
  refusal: one line each, naming the spec, the repo in a workspace, the branch, short before and after shas and the
  count, or the refusal's reason. With none, the file is byte for byte as 0.5.0 renders it.
- *The skill (R15).* `{{?FOLD_FIXUPS}}` lines go after the `complete: true` bullet (`skills/hawthorne/SKILL.md:153-156`
  on `060f3d2`; design §6 says `:151-154`). They say: the fix round commits each fix with `git commit -m 'fixup!
  <subject of the commit it fixes>'` (the overlay allows `git commit -m *`; `--fixup` isn't in it); run `hawthorne fold
  <spec>` after the last fix round and before `{{AGENT_VERIFIER}}`; on exit 3, keep the fixups, say so in the evidence
  and carry on (not a park); stop on a halt. No stacked conditions (journal, S4 T5: `kit-info render` can't stack them).
- *Byte-identical, read strictly (R3, R11, R15).* The reference for "as 0.5.0" is a fixture rendered from the code as
  it is when the test-writer starts (core-status-people T4's precedent), because tests must not need git history. T4's
  test-writer renders the dry run and the overlay; the morning report's reference is the locked
  `tests/fixtures/morning-actions-0.4.0.txt`; the skill's is the locked `render-0.4.0.sha256`.
- *Design's assumptions, checked as asked:*
  - **The verify stamp is content-based, not commit-based,** so a tree-identical fold keeps it valid. The stamp is
    `kit_scope_fingerprint` (`lib/kit-common.sh:86-89`), a sha256 of every tracked and untracked file's content
    (`lib/common.sh:260-277`); no sha or branch goes in. Confirmed by reading, not by a run.
  - **A worktree-mode ship branch always holds task merges.** The skill merges every task with `git merge --no-ff`
    (`skills/hawthorne/SKILL.md:135`), the overlay allows only that form (`lib/hawthorne/overlay.sh:134`), and task
    branches stay until the morning cleanup (`report.sh:176-207`). So in worktree mode check 7 (and check 8) refuse,
    as D-2 A accepts. Confirmed by reading the skill and the overlay, not on a mock run.
  - **git 2.43** is covered by the argv shape (T6's wrapper), not by running it; this machine has 2.53.
- *No locked test pins `git rebase`* (a grep of `tests/` on `060f3d2` finds no `rebase`), and none counts
  `HW_FORBIDDEN`'s entries or `kit-info forbidden`'s lines. On main, `hawthorne lint-overlay` already refuses
  `Bash(git rebase *)`, but only as "git rebase isn't something a run needs a rule for" (`overlay.sh:214-218`); after
  T4 it is refused earlier, at `:213`, as "a run never does this: rewriting history (use hawthorne fold)". T4's test
  checks the reason, so it proves the new entry and not the old whitelist.
- *Production actions:* none. Nothing is deployed, migrated or published, and no hosted database is involved.

## Needs attention

1. **e2e: no e2e task.** `kit-info slots e2e` gives the kit's Playwright slot, which is for UI and HTTP journeys. This
   spec changes a command-line verb, a run rule and text output. Each test drives `$CORE/bin/*` end to end on scratch
   repos and workspaces, on both mocks.
2. **T6 is L** (about 420 lines, the code about 160). It's kept whole because the start record's only reader is the
   verb's refusal for a missing start, and the review takes the verb and its start together. Its test-writer's
   throwaway reference is most of the verb, so budget it as the night's longest task.
3. **The plan adds four refusals and one flag to R4 and R6** (Settled: the start as an ancestor, `REVERT_HEAD`,
   `sequencer` and `BISECT_LOG`, every ref rather than five namespaces, a target newer than its fixup, and
   `--no-update-refs`). Each only tightens. T2 writes them into ADAPTER.md, so the docs match the code.
4. **The fold isn't refused outside a running run.** R2 says the lead runs it; nothing in R4 stops the user running it
   from their own shell in the morning against the last run file (repo D-3's option B, out of scope). It's no less
   safe than when the lead runs it. The reviewer judges whether that needs a refusal; the plan doesn't add one.
5. **Known limits to write into release-notes.md (T8):** raw-rebase spellings `HW_GIT` shares with the push entry; a
   short sha of twelve or more characters (repos over about four million objects) can still be redacted in the
   report; a worktree-mode run never folds (D-2 A).
6. **Two `agent-verify` runs in one checkout wipe each other's logs** (journal, S3). Nobody starts a second one in the
   main checkout during the run. `test-moab.sh` is slow; start it first in each "before committing" list.
7. **requirements.md still says "Status: draft"**, though `kit-status` shows it approved. The lead may leave it.

## How the plan is built

- **One package.** `agent-verify paths` shows one root and no `package.json`. `fast` is `EXTRA_FAST_CMD`, which is
  `tests/run.sh`: every `tests/test-*.sh` in parallel (D-5 A), then shellcheck 0.11. With 192 files, allow about 5-6
  min.
- **Verify lines.** Each task's verify is its own new test file, then `agent-verify fast`, once. No task runs `full`.
  The lead runs `agent-verify full` on the ship branch after T8, in the background, while the reviewer reads.
- **Tests first, inside each id (core-config-trust D-1 A).**
  - The test-writer writes only the files under *tests*, and commits them as `test(Tn): …`.
  - The implementer writes only the files under *code*, and commits them as `feat(Tn): …`.
  - A wrong test goes back to the test-writer, as a new file: once committed, a test is locked. Never a
    `git reset` to edit one (journal, S5).
- **Order: T2, then T4, T6, T8.** T4 and T6 share no file (T4: `policy.sh`, `overlay.sh`; T6: `run.sh`, the dispatch
  line of `bin/hawthorne`), so the DAG lets T6 run if T4 parks. T6 and T8 share `lib/hawthorne/run.sh`; T2 and T8
  share `release-notes.md`; T2 and T6 share `bin/hawthorne` (header, then dispatch). Hawthorne runs one foreground task
  at a time, in index order.
- **Frozen here:**
  - every existing `tests/test-*.sh`, plus `tests/lib.sh`, `tests/run.sh` and `tests/stub-claude.sh`; every existing
    fixture line (`render-0.4.0.sha256` and `morning-actions-0.4.0.txt` included) and every existing mock line;
  - `hooks/`, `lib/kit-rules.sh`, `lib/kit-common.sh`, `lib/common.sh`, `lib/redact.sh`, `lib/steps.sh`,
    `lib/status/`, `lib/moab/`, `lib/verify/`, `lib/stacks/`, `lib/install/`, `lib/hawthorne/session.sh`;
  - in `lib/hawthorne/policy.sh`, everything but the one new `HW_FORBIDDEN` entry (`hw_touches_base` included);
  - `bin/agent-verify`, `bin/kit-status`, `bin/moab`, `bin/kit-info` outside `cmd_health`, `is_derived` and
    `render_value`, `tools/`, `rules/`, `templates/`, `agents/` and every skill but `skills/hawthorne/SKILL.md`.

  A task that needs anything else stops and reports it.
- **Rules for every task (R19, as core-config-trust R27-R29):**
  - A new test file is mode 100755 (`git ls-files -s`) and `shellcheck -x -S style` clean (0.11, SC2329 and SC2154
    included) from the repo root before its first commit. It holds no run of twelve digits: write `touch -d @<epoch>`.
  - Tests source `tests/lib.sh` and call the core by path (`$CORE/bin/hawthorne`, `$CORE/bin/kit-info`,
    `$CORE/hooks/hawthorne-guard.sh`). They use both mocks, through scratch copies under `$WORK`. Aim for under a
    minute per file.
  - Pin only what you depend on. Never pin `KA_KEYS`' length, `HW_FORBIDDEN`'s length, a `--help` range or the whole
    health output.
  - A test that reads `docs/specs/` skips without `$CORE/docs/specs`, printing `# SKIP` (R18).
  - The test-writer checks its cases against a throwaway reference in `$TMPDIR`, built with `cp -R` and the file
    tools, one plain command per call (journal, S1: a run's gate refuses compound commands from subagents). The lead
    copies the reference patch to `.agent/tmp/` for the implementer.
  - Scratch repos' working branch is never named `main` (journal, S1). Ship branches in tests are `ship/<slug>`, from
    the mock's `BRANCH_PREFIX`.
  - A git wrapper first on PATH (`$WORK/bin/git`) records argv to a file and runs the real git by absolute path,
    found once with `command -v git` before PATH changes.
  - Capture first, then grep; never `cmd | grep -q` under `pipefail`. Never `while … done < <(cmd)` where an empty
    result would mean "allow" (AGENTS.md Traps).
  - Synthetic data only. No test, fixture or commit message names a deploy command, an env file in a command line,
    git's hook-skipping flag spelled as an option, or one of the user's Moab commands (CLAUDE.local.md, journal S2b).
    A commit message never holds a dash-n option. The test cases that must hold such text (T4's "still refused"
    cases) build it in the test from pieces, or read it from a file written with the file tools.
  - Commit named paths only (`git add <files>`), never `-A`.

## Tasks

### T2: The interface: the key, health, the derived name, the help line, docs, fixtures, mocks, release notes (tasks.md T1 + T2)
- verify: `bash tests/test-kit-info-fold.sh && agent-verify fast`
- goal: register `RUN_FOLD_FIXUPS` at 0.5.0's behaviour (`off`), FAIL health on any other value than `off` or `on`,
  set the derived `FOLD_FIXUPS` only for `on`, list the verb in `hawthorne --help`, and document the key, the verb, its
  refusals and its undo
- requirements: R1, R15 (the derived name), R16, R17, R18, R19, R20
- size: M (about 180 lines: a test of about 110; 1 `KA_KEYS` row; 1 health line; 2 derived-name lines; 1 header line
  and the help range; 1 AGENTS.md change; about 25 ADAPTER.md lines; 1 MIGRATION.md row; 2 fixture lines; 2 mock
  lines; about 15 release-note lines)
- milestones: M2
- owns:
  - tests (test-writer): `tests/test-kit-info-fold.sh` (new). The cases:
    - with no adapter, `kit-info get RUN_FOLD_FIXUPS` and `--json` give `off`; both mocks as committed read back `off`
      from `adapter`; a scratch copy with `RUN_FOLD_FIXUPS=on` appended reads back `on`;
    - health FAILs for `yes`, `On`, `ON`, `true`, `1` and the empty string written out, naming the key; it has no FAIL
      for `off` or `on`; both mocks as committed are health-clean (no new FAIL or WARN line);
    - `kit-info render` of a scratch template holding a `{{?FOLD_FIXUPS}}` line and a `{{!FOLD_FIXUPS}}` line keeps
      only the first with `on`, and only the second with `off`, `On` and the default;
    - `$CORE/bin/hawthorne --help` prints a line holding `hawthorne fold <slug> [--repo <r>]`, and its last line is
      still the `HAWTHORNE_NOW` line;
    - MIGRATION.md's `## New adapter keys` has a `RUN_FOLD_FIXUPS` row with `(0.6.0)` and the default `off`;
    - ADAPTER.md's "A run's overlay" names the key, `hawthorne fold`, "rewriting history" among the core's forbidden
      list, each refusal of Settled's checks 1-9 by a word or phrase, and `branch -f` as the undo;
    - `docs/specs/core-hawthorne-fold/release-notes.md` exists, names the key and the verb, calls the raw-rebase
      refusal a tightening for every kit, and calls the fold opt-in. Only when `$CORE/docs/specs` exists; otherwise
      `# SKIP` (R18).
  - code (implementer):
    - `lib/adapter.sh`: design §7's row, after `PROTECTED_PATHS`'s (`:83`). No `KA_FUNCTIONS` change;
    - `bin/kit-info`: `cmd_health`, one `case` line after `CHECK_WORKSPACE_REPOS`'s (`:370`); `is_derived` (`:586-592`)
      and `render_value` (`:593-609`): `FOLD_FIXUPS`, set to `yes` only when the key is exactly `on`;
    - `bin/hawthorne`: one header line under "/hawthorne run", after `halt`'s (`:27`), and the `--help` range at `:51`
      from `2,29` to `2,30`;
    - `AGENTS.md`: `hawthorne` `2,29` becomes `2,30` (`:30`), in the same commit (R17);
    - `ADAPTER.md`: "A run's overlay" (`:268-294`): the key's row; "rewriting history" in the forbidden-list prose; a
      paragraph on the verb: opt-in, the lead's, in place only (D-2 A), Settled's refusals in order, the tree check
      and the reset, what it records, and the undo step;
    - `MIGRATION.md`: one `## New adapter keys` row, `(0.6.0)`;
    - `tests/fixtures/kit-info-defaults.tsv` and `tests/fixtures/kit-info-full.tsv`: one line each, at the `KA_KEYS`
      position;
    - `tests/mocks/web/kit/adapter.conf` and `tests/mocks/workspace/kit/adapter.conf`: `RUN_FOLD_FIXUPS=off`, appended
      (Settled; `git diff` shows one `+` line each);
    - `docs/specs/core-hawthorne-fold/release-notes.md` (new): CHANGELOG lines for 0.6.0: the key and the verb
      (opt-in, in place only), the start record in every run, and raw `git rebase` refused in a run for every kit, a
      tightening (D-1 A). T8 adds the known limits.
- deps: none
- before committing, these locked suites must pass unchanged:
  - `tests/test-kit-info.sh`, `test-migration.sh`, and every `tests/test-kit-info-*.sh` (`config-trust`,
    `pipeline-places`, `stamp-dir`, `stamp-trust`, `status-people`, `verify-kit`);
  - `test-pipeline-keys.sh`, `test-install-keys.sh`, `test-verify-keys.sh`, `test-kit-hooks-keys.sh`,
    `test-steps-docs.sh` and `test-slots-kit-info.sh` (they read the fixtures and `KA_KEYS`);
  - `test-install-mocks.sh` (both mocks health-clean), `test-pipeline-isolation.sh` (the render sums, with `off`
    written out), `test-release-files.sh` (the `--help` ranges) and `test-clean.sh`.
- risk: medium. `lib/adapter.sh` and ADAPTER.md are risk paths (`RISK_PATHS` adapter), and the mocks feed about 100
  locked tests. A mock value that changed one of them is caught here.

### T4: The forbidden entry and the overlay rule (tasks.md T3 + T4)
- verify: `bash tests/test-contract-fold.sh && agent-verify fast`
- goal: a run refuses raw `git rebase` in command position, in any repo and on any branch, for every kit, labelled
  "rewriting history (use hawthorne fold)"; every other entry still refuses what it did; a mention still passes; with
  `on` the overlay and the dry run carry `hawthorne fold *`, and with `off` they are 0.5.0's byte for byte
- requirements: R3, R12, R13, R14, R19, R20. D-1 A
- size: M (about 230 lines: a test of about 170 and a reference fixture of about 60; 1 entry in `policy.sh`; about 3
  lines in `overlay.sh`)
- milestones: M2
- owns:
  - tests (test-writer):
    - `tests/fixtures/hawthorne-overlay-0.5.0.txt` (new): on a fixed scratch spec on each mock (two tasks, fixed
      verify commands), the `hawthorne dry-run` table and the written overlay's `permissions.allow` list, with `$WORK`
      and `$CORE` replaced by `@WORK@` and `@CORE@` (each also in its `pwd -P` spelling) and the run id by `@RUN@`,
      in `@@ <mock>` sections as `morning-actions-0.4.0.txt` does. Rendered from the code as it is when T4 starts
      (0.5.0 plus T2, which touches neither file), and its header says so;
    - `tests/test-contract-fold.sh` (new), on both mocks, the guard fed as `tests/stub-claude.sh`'s `guard` feeds it
      (`$CORE/hooks/hawthorne-guard.sh` in a scratch run). Each refused case sits next to an allowed twin that differs
      only in the checked part (R14: both sides). The cases:
      - refused, with "rewriting history" in the reason: `git rebase main`, `git rebase -i HEAD~2`,
        `git rebase --autosquash x`, `git rebase --abort`, `git -C sub rebase x`, `git -c a=b rebase x`,
        `git --no-pager rebase x`, `true && git rebase x`, `true; git rebase x`, `env git rebase x`,
        `bash -c 'git rebase x'`, `GIT_SEQUENCE_EDITOR=: git rebase -i x`; each on the ship branch, on a task branch
        and in a repo whose branch isn't the base; with `RUN_FOLD_FIXUPS` at the default and with `on`;
      - still refused, each with its own 0.5.0 label: `git commit --amend`, a commit with the hook-skipping option
        (built from pieces), `git -c core.hooksPath=/x commit -m x`, `git push`, `git pull`; and `git rebase` on the
        base still names the base when `hw_touches_base` is asked (design §3);
      - passing: `git commit -m "fix: git rebase is refused now"`, `echo git rebase`, `cat docs/git-rebase.md`,
        `grep -n rebase lib/hawthorne/policy.sh`, `hawthorne fold x` and `hawthorne fold x --repo pkga`;
      - `hawthorne lint-overlay` on an overlay holding `Bash(git rebase *)` exits 2, with "rewriting history" in the
        reason (Settled); `hawthorne overlay --add 'git rebase -i *'` exits 2 the same way;
      - `kit-info forbidden` lists `core	rewriting history (use hawthorne fold)	…`, and still the push line;
      - R3: with `off` (the mock as committed, and with `RUN_FOLD_FIXUPS=off` removed from a scratch copy), the dry
        run and the overlay's allow list equal the fixture, byte for byte, and hold no `hawthorne fold`; with `on`,
        the dry run lists `hawthorne fold x` as allowed by `hawthorne fold *`, and the allow list is the fixture's
        plus exactly `Bash(hawthorne fold *)`; the `on` overlay passes `lint-overlay`.
  - code (implementer):
    - `lib/hawthorne/policy.sh`: design §3's entry in `HW_FORBIDDEN`, after "amending a commit" (`:63`). Nothing else
      in the file;
    - `lib/hawthorne/overlay.sh`: in `hw_needed` (`:125`), after the `hawthorne halt *` row (`:153`), the row
      `'hawthorne fold *' 'hawthorne fold x' "fold the night's fixup commits"`, printed only when `ka_get
      RUN_FOLD_FIXUPS` is exactly `on`. Nothing else in the file.
- deps: T2
- before committing:
  - `test-moab.sh` (start it first: it runs real Hawthorne nights on both mocks), `test-contract.sh`, every
    `tests/test-hawthorne-*.sh`;
  - the run guard's other suites: `test-kit-actions-forbidden.sh`, `test-kit-fail-closed.sh`,
    `test-kit-review-fixes.sh`, `test-hawthorne-session-env.sh`, `test-config-trusted-review-r1.sh` and `-r2.sh`,
    `test-install-review-s4b.sh`, `test-status-answer-label.sh`;
  - T2's `test-kit-info-fold.sh`.
- risk: high. It changes what a run may never do (campaign Delegation allows exactly this one), in `policy.sh`, a risk
  path the guard hook reads on every Bash call. It only adds, and the entry must stay in command position so commit
  messages pass (AGENTS.md: a forbidden-command change needs a case on both sides).

### T6: The verb and the start record (tasks.md T5 + T6)
- verify: `bash tests/test-hawthorne-fold.sh && agent-verify fast`
- goal: `hawthorne task <slug> <id> start` records each repo's start once a spec a run; `hawthorne fold <slug> [--repo
  <r>]` folds the night's own linear, unshared `fixup!` commits on the ship branch in place, proves the tree identical,
  records each outcome in the run JSON, and otherwise leaves the branch exactly at its pre-fold sha
- requirements: R2, R4, R5, R6, R7, R8, R9, R10 (the JSON), R19, R20. D-2 A
- size: L (about 420 lines: a test of about 260; about 160 lines in `run.sh`; 1 dispatch line). Kept whole: Needs
  attention 2
- milestones: M2
- owns:
  - tests (test-writer): `tests/test-hawthorne-fold.sh` (new), on scratch copies of both mocks with
    `RUN_FOLD_FIXUPS=on` appended (except the `off` case), a scratch run made as
    `tests/test-hawthorne-decide-floor.sh` makes one (preflight, then init), `hawthorne task <slug> T1 start` called
    after `git switch -c ship/<slug>` (as the skill's step 1 does), commits made on `ship/<slug>` in the main checkout,
    and `$CORE/bin/hawthorne fold` called directly. "Nothing changed" means the ship branch's sha, its tree, HEAD's
    branch, `git reflog` of the branch and `git for-each-ref` output are the same before and after. The cases:
    - R5: the run JSON gets `.specs[0].starts["."]` with the branch, the ship sha and a time at T1's start; a second
      task's start, a resumed run and a second `start` of T1 leave it unchanged; with the branch missing and the spec
      stacked (`--from`), the `from` branch's sha; with neither, the base's; in the workspace mock, one start a repo;
    - R5, the other side: a ship branch carrying an earlier night's commits gets its current sha as the start, and a
      `fixup!` of a commit below it is refused (target not in range), nothing changed (campaign S6: "a commit older
      than the branch's recorded start");
    - R7, the fold: two commits, a third, then `fixup! <first>` and `fixup! <second>`: exit 0; the tree
      (`rev-parse ship^{tree}`) is byte-identical; no `fixup!` subject remains in `start..ship`; the after sha
      differs; the branch has two commits fewer; the commits below the start keep their shas;
    - nothing to fold: a range with no `fixup!` exits 0, prints "nothing to fold", records nothing, changes nothing;
    - R4, each refusal on its own, exit 3, the reason printed, nothing changed, the refusal recorded: HEAD on another
      branch; a detached HEAD; ship named as the base (a scratch run whose ship is the base's name); a modified file;
      an untracked file; a merge in progress (a conflicted `git merge`); a cherry-pick in progress; no recorded start
      (the key removed from a copy of the run JSON); a start that isn't an ancestor; a `--no-ff` merge in the range
      (D-2 A); the range held by another local branch, by a tag, by `refs/remotes/origin/x` (made with `git
      update-ref` in the test), by `refs/stash` (a stash made on ship), and by a linked worktree's detached HEAD; a
      `squash!` and an `amend!` commit; `fixup!x` with no space; a `fixup! y` with no `y` in range; a `fixup! y` with
      two commits subject `y`; a `fixup! y` older than `y`; a nested `fixup! fixup! y`;
    - R8: a conflict (a fixup whose change can't move past a later commit): exit 3, `git rebase --abort` ran, the
      branch is back at the pre-fold sha with the same tree, no rebase in progress, the refusal recorded;
    - R7, the other side: a git wrapper first on PATH that, after the real `git rebase` succeeds, adds a commit
      changing a file: exit 3, the branch reset to the pre-fold sha, the diffstat printed, recorded;
    - the failure table's last row: a wrapper that makes `git reset --hard` fail after a forced conflict: exit 3, and
      the run's `stop_reason` is `other` with both shas in `stop_detail`;
    - R6: the wrapper's recorded argv for the rebase is `-C <repo> rebase -i --autosquash --no-update-refs <start>`,
      with `GIT_SEQUENCE_EDITOR` and `GIT_EDITOR` both `:` in its environment; no token anywhere in any recorded git
      call equals `--no-verify`, `--exec`, `--rebase-merges`, `--autostash`, or starts `core.hooksPath`; and no
      `rebase` call has `--autosquash` without `-i`;
    - R10 (the JSON): a fold's record has the repo, the branch, the start, full before and after shas, `fixups: 2`, a
      time and `outcome: "folded"`; a refusal's has the reason and `outcome: "refused"`;
    - R2: with `off` (the mock as committed), exit 2, nothing changed, nothing recorded; from a linked worktree, exit 2;
      an unknown spec, exit 2; `--repo nosuch`, exit 2;
    - R9, the workspace mock: two repos each with fixups on `ship/<slug>`, one dirty: exit 3, the clean one folded
      tree-identical and recorded, the dirty one unchanged and recorded as refused; a third repo with no fixups isn't
      touched or recorded; `--repo <the clean one>` alone exits 0 and never reads the other;
    - a two-line first paragraph as a target's subject: the outcome is folded tree-identical, or refused with the
      branch unchanged, never a changed tree (Settled, check 9).
  - code (implementer):
    - `lib/hawthorne/run.sh`:
      - `cmd_task`'s `start` branch (`:468-471`): before its `st_update`, per repo (`hw_repos`), when the spec has no
        start for it, the sha Settled names; written in the same `st_update` (one write), a note for a failed lookup;
      - `cmd_fold` (new), after `cmd_halt` or beside `cmd_spec`: Settled's checks 1-9 in order, the rebase, the abort
        and reset, the after-check, the halt, and one `st_update` per repo for its record. Private helpers for the
        per-repo dirty read and the in-progress read, named as the file names others (`hw_*`). It holds no lock of its
        own (Settled);
    - `bin/hawthorne`: `fold) cmd_fold "$@" ;;` in the dispatch (`:57-78`). The header is T2's.
- deps: T2
- before committing:
  - `test-moab.sh` (start it first), `test-contract.sh`, every `tests/test-hawthorne-*.sh`;
  - `test-status-handoff.sh`, `test-hawthorne-report-redaction.sh`, `test-steps-report.sh` and
    `test-steps-report-edges.sh` (they read run files; `starts` must not show);
  - T2's and T4's new tests.
- risk: high. This is the plan's one relaxation of a run rule (F-1): the script rewrites history. Every invariant is the
  script's (AGENTS.md); a check that can be got round rewrites a commit the user hasn't seen or that someone else
  holds. Off by default, and the identical-tree check with the reset backs every case.

### T8: The record shown, the morning report, the skill, and the release notes' last lines (tasks.md T7 + T8)
- verify: `bash tests/test-hawthorne-fold-report.sh && agent-verify fast`
- goal: the run's Markdown and the morning report show each fold (short before and after shas, the count) and each
  refusal (its reason), with an undo step per fold in the copy-ready format; nothing changes for a run with no fold;
  the hawthorne skill tells the lead when and how to fold, only with `on`
- requirements: R10 (the Markdown), R11, R15, R18, R19, R20
- size: M (about 210 lines: a test of about 150; about 10 lines in `hw_render`; about 35 in `report.sh`; about 6
  skill lines; about 8 release-note lines)
- milestones: M2
- owns:
  - tests (test-writer): `tests/test-hawthorne-fold-report.sh` (new), on both mocks. Run files are hand-written, as
    `tests/test-status-handoff.sh`'s `morning_section` writes them, plus one real fold on the web mock (as T6's test
    makes one) for real shas. The cases:
    - R10: a run with one fold and one refusal: `run-<id>.md` has a `## Folds` section naming both (the spec, the
      branch, the short shas and `2 fixups`; the refusal's reason); with neither, it has no `## Folds` and equals the
      same run's Markdown rendered without `folds` and `starts` fields, byte for byte;
    - R11: the morning report's spec section has the fold's line and an optional step whose block is exactly
      `git -C <absolute repo> branch -f ship/<slug> <before, short>`, before the kit's push step; the refusal is a
      line saying the fixups are still on the branch, with its reason, and no step; the report's step blocks pass
      `steps_lint --generated`; in the workspace mock, one line and one step per repo that folded, each with its own
      repo path;
    - R11, the undo works: running the step's command on the real fold's repo (with the ship branch not checked out)
      puts the branch back at the before sha;
    - R11, the other side: `morning_section`'s run with `starts` added and no `folds` gives the
      `tests/fixtures/morning-actions-0.4.0.txt` section on each mock, byte for byte;
    - R15: `kit-info render skills/hawthorne/SKILL.md` with `on` (scratch copy) holds the three things (`fixup! <`,
      `hawthorne fold`, before the verifier; exit 3 keeps the fixups and isn't a park), and with the mock as committed
      its sha256 equals the mock's `hawthorne` line in `tests/fixtures/render-0.4.0.sha256` (normalized as that
      file's header says);
    - R18: release-notes.md names the known limits of Needs attention 5. `# SKIP` without `$CORE/docs/specs`.
  - code (implementer):
    - `lib/hawthorne/run.sh`: `hw_render` (`:105-127`) only: the `## Folds` section (Settled). Nothing else in the
      file;
    - `lib/hawthorne/report.sh`: in `hw_section_actions` (`:106-174`), the fold lines and undo steps (Settled: where,
      the form, short shas), through `hw_cmd_step --suffix`; null-safe reads;
    - `skills/hawthorne/SKILL.md`: the `{{?FOLD_FIXUPS}}` lines after the `complete: true` bullet (`:153-156`) only;
    - `docs/specs/core-hawthorne-fold/release-notes.md`: the known limits (Needs attention 5) and anything the
      reviews add.
- deps: T6
- before committing:
  - `test-status-handoff.sh` (the 0.4.0 morning fixture), `test-hawthorne-report-redaction.sh`, every
    `tests/test-steps*.sh`, `test-pipeline-isolation.sh` (the render sums) and every `tests/test-pipeline-*.sh`,
    `test-slot-templates.sh`;
  - `test-moab.sh` (start it first: it writes morning reports), `test-contract.sh`, every `tests/test-hawthorne-*.sh`;
  - `test-release-files.sh`, `test-clean.sh`, and T2's, T4's and T6's new tests.
- risk: medium. The report is what the user acts on in the morning; a wrong undo step or a redacted sha would send
  them wrong. The no-fold paths are pinned to locked fixtures.

### T10: Fix round 3: the fold reads only a worktree's own refs (tasks.md T9 + T10; S6b)
- verify: `bash tests/test-hawthorne-fold-review-r3.sh && agent-verify fast`
- goal: review-s6-r2b.md's H1 and H3 closed: `hw_fold_held` counts a linked worktree as holding the range unless git's
  own dir for it is an admin dir whose `gitdir` file points back at `<path>/.git`, so an edited `.git` file or a
  `GIT_DIR` in the fold's environment is refused, never read as another worktree's refs
- requirements: R4 (a commit any worktree holds). D-3 A
- size: S (about 3 lines in `run.sh`, a new test of about 120 lines, one known-limit line)
- when: added at S6's check-in (D-3 A), the only task in S6b (campaign D-16 A), on main after S6's merge.
- how: the candidate in the main checkout's `.agent/tmp/review-s6-r2b/candidate-fix.sh` (it patches a scratch copy;
  the implementer writes the same two lines and the `gd` local into `hw_fold_held` with the file tools). On a scratch
  copy it gave `repro.sh` 12 of 16 (only H2, a known limit) and `repro-gitdir.sh` 4 of 4, and the fold tests passed.
- owns:
  - tests (test-writer): `tests/test-hawthorne-fold-review-r3.sh` (new, mode 100755), on both mocks, built from
    `repro.sh` (H1 `decoy`, `main`, and the `gone` control) and `repro-gitdir.sh` (H3 and its control), plus an intact
    worktree that holds nothing, where the fold still folds;
  - code (implementer): `lib/hawthorne/run.sh` (`hw_fold_held` only); `docs/specs/core-hawthorne-fold/release-notes.md`
    (one known-limit line: a worktree made with git's relative-paths option has a relative `gitdir` file and is
    refused, so the fold doesn't run until it's repaired with absolute paths).
- deps: none (S6 merged)
- before committing: every `tests/test-hawthorne-fold*.sh`, `tests/test-contract-fold.sh`, `test-contract.sh`,
  `test-clean.sh`.
- risk: high. It tightens a guard's refusal, which is the direction that fails closed; a check that can be worded
  around fails open, which is why round 4 reviews it.

### T12: Fix round 6: the fold's two listings read no file another process can unlink (tasks.md T11 + T12; S6c)
- verify: `bash tests/test-hawthorne-fold-review-r6.sh && agent-verify fast`
- goal: review-s6b-r6.md's R6-1 and R6-2 closed: `hw_fold_held`'s `find` listing and `hw_repo_dirty`'s
  `git status -z` read each come through a process substitution that ends with the producer's exit status, and a
  missing or non-zero status fails the function, so a concurrent deleter in `TMPDIR` makes the fold refuse, never
  read "nothing holds" or "clean"
- requirements: R4 (a tree that isn't clean, and a commit any worktree holds, are refused). D-5 A
- size: S (about 5 lines in each function, a new test of about 150 lines, two release-notes lines)
- when: added at S6b's check-in (D-5 A), the only task pair in S6c (campaign D-17), after the user's locked edit to
  the r4 suite (R5-7's gate) is on the branch.
- how: R6-1's candidate in the main checkout's `.agent/tmp/review-s6b-r6/splice-candidate.py` (it patches a scratch
  copy; the implementer writes the same lines with the file tools). On a scratch copy it folded 0 of 8 races, and
  every fold suite passed (review-s6b-r6.md, R6-1). R6-2 is the same shape, untested: a `status-exit=` sentinel.
- owns:
  - tests (test-writer): `tests/test-hawthorne-fold-review-r6.sh` (new, mode 100755), on both mocks, from `repro6.sh`
    case race and `repro6d.sh`, with an intact-worktree control that still folds under the deleter;
  - code (implementer): `lib/hawthorne/run.sh` (`hw_fold_held` and `hw_repo_dirty` only);
    `docs/specs/core-hawthorne-fold/release-notes.md` (R6-3's noglob line reworded, R6-4's PATH and environment
    line added, both as review-s6b-r6.md words them).
- deps: none (T10 merged on the branch)
- before committing: every `tests/test-hawthorne-fold*.sh`, `tests/test-contract-fold.sh`, `test-contract.sh`,
  `test-clean.sh`.
- risk: high. It changes how a guard reads what it refuses on; a read that can fail silently fails open, which is
  why round 7 reviews it.

## S6c: the review of T12, and its exit criteria

1. `agent-verify full` on the ship branch, in the background.
2. **Round 7**: a narrow review of T12 with the Codex second opinion, against main after S6b's merge. It tries other
   ways to make either read end early with status 0 (a signal to the producer, a closed stdin, `ulimit`, a
   producer that prints the sentinel itself), and checks R6-3's and R6-4's lines against what the fold does.
3. Under D-13 A, a finding that fails open against main gets a fix with a test in a new file and that fix its own
   review; any other is a known limit in release-notes.md. Capped there: what's left is filed as a brief in
   `docs/proposals/core-hawthorne-fold-review-s6c.md`.
4. The verifier, then `hawthorne spec core-hawthorne-fold done`.

| # | criterion (campaign.md, S6c) | proved by |
|---|---|---|
| 1 | T11 and T12 done; `tests/run.sh` passes with shellcheck run, the gated r4 suite included | T12's `agent-verify fast`; the lead's `agent-verify full` |
| 2 | on both mocks, R6-1's and R6-2's races refused with nothing moved or lost; the fold still folds with every worktree intact | `test-hawthorne-fold-review-r6.sh` |
| 3 | round 7 with Codex; fail-open findings fixed with a test, others known limits; verifier READY or names what's left | the steps above |

S6c's time, an estimate from S6b's measured figures (2.6 h for T10 and three review rounds): start 15 min, T11 and
T12 30 min, round 7 about 1 h, verifier 15 min: about 2 h, more with a fix round.

## S6b: the review of T10, and its exit criteria

1. `agent-verify full` on the ship branch, in the background.
2. **Round 4**: the reviewer with the Codex second opinion on T10, against main after S6's merge. It tries other
   ways to make `git -C <worktree>` read a git dir that isn't the worktree's own (`GIT_COMMON_DIR`, `GIT_WORK_TREE`,
   a symlinked admin dir, a `gitdir` file that names a different path to the same `.git`).
3. Under D-13 A, a finding that fails open against main gets a fix with a test in a new file
   (`tests/test-hawthorne-fold-review-r4.sh`) and that fix its own review; any other is a known limit in
   release-notes.md. Capped there: what's left is filed as a brief in `docs/proposals/core-hawthorne-fold-review-s6b.md`.
4. The verifier, then `hawthorne spec core-hawthorne-fold done`.

| # | criterion (campaign.md, S6b) | proved by |
|---|---|---|
| 1 | T10 done with its new test file; `tests/run.sh` passes with shellcheck run | T10's `agent-verify fast`; the lead's `agent-verify full` |
| 2 | on both mocks, H1's layouts and H3 refused; the fold still folds with every worktree intact | `test-hawthorne-fold-review-r3.sh` |
| 3 | round 4 with Codex; fail-open findings fixed with a test, others known limits; verifier READY or names what's left | the steps above |

S6b's time, an estimate from S5b's measured figures (T10 S 12 min, its wrap-up about 1.9 h): start 15 min, T10
20 min, round 4 and a possible fix round with its review about 1.5 h, verifier 15 min: about 2.3 h.

## The review, and what's after T8 (the stage's, not a task)

1. `agent-verify full` on the ship branch, in the background.
2. **Round 1**: the reviewer with the Codex second opinion, on T2-T8 together, diffing the ship branch against main at
   `060f3d2` (Settled). It reads the verb as the relaxation it is (Settled: what fails open here), and checks the
   plan's added refusals and flag (Needs attention 3), Needs attention 4, the fixture headers, and that `off` changes
   no render, overlay or report.
3. **Fix round 1**: confirmed findings go back to one implementer, each with a test in a new file
   (`tests/test-hawthorne-fold-review-r1.sh`, written by a test-writer first).
4. **Round 2** (repo D-3 A's one more round): the reviewer and Codex on the verb and the guard again, against main at
   `060f3d2`, including fix round 1.
5. **Fix round 2, and its own review** (AGENTS.md: a fix round that touches a guard or a hook gets its own review, and
   fix rounds here have loosened what they fixed): only for findings that fail open against main (Settled), in
   `tests/test-hawthorne-fold-review-r2.sh`; anything else is a known limit in release-notes.md. Capped there
   (campaign Risks: at most one capped round more); what's left is filed as a brief in
   `docs/proposals/core-hawthorne-fold-review-s6-r2.md`.
6. The verifier, then `hawthorne spec core-hawthorne-fold done`. The verifier's evidence names the branch's head sha.

## S6's exit criteria, and what proves each

| # | criterion (campaign.md, S6) | proved by |
|---|---|---|
| 1 | every task done; `tests/run.sh` passes with shellcheck run | each task's `agent-verify fast`; the lead's `agent-verify full` after T8 |
| 2 | on both mocks, folds with a byte-identical tree; refuses the base, a dirty tree, a remote-tracking ref, another local ref, a commit older than the start; a conflict or a tree difference resets to the pre-fold sha; off by default | T6 (`test-hawthorne-fold.sh`: the fold, each R4 case, R5's other side, R7 and R8, `off`); T2 (the default) |
| 3 | in a run, raw `git rebase` refused; `commit --amend` and `core.hooksPath` still are; both sides in a new contract test file | T4 (`test-contract-fold.sh`) |
| 4 | works on git 2.43 (`rebase -i`, no-op sequence editor); before and after shas in the run JSON and the morning report | T6 (the argv case, the JSON record); T8 (the report) |
| 5 | review with the Codex second opinion and one more round; every confirmed finding fixed with a test, or filed as a brief | the review section above, rounds 1 and 2 and the fix round's review |

## Night

S6 has 8 h (campaign Budget). These figures are measured, from the runs' JSON in `.agent/hawthorne/` in the main
checkout:
- S5 (`run-20261129T035619Z`, 5.8 h): tasks M 23, 32 and 29 min, L 39 min; a release S task 12 min;
- S5b (`run-20261129T110623Z`, 3.25 h): T10 S 12 min, T12 M 20 min, then its wrap-up (round 4, three tightening fix
  rounds, the verifier) about 1.9 h;
- S4: 17 min from start to the first task; its wrap-up with a guard round 61 min.

Each task figure includes the test-writer, the implementer, the locked suites and one `fast` (about 5-6 min).

| step | estimate | running total |
|---|---|---|
| start: approval to the first task (S4: 17 min) | 15 min | 0.25 h |
| T2 interface (M; S5 T2 23 min) | 25 min | 0.7 h |
| T4 forbidden entry and overlay (M, a fixture, `test-moab.sh` before committing) | 35 min | 1.25 h |
| T6 the verb and the start (L; S5 T8 39 min, and a larger reference) | 55 min | 2.2 h |
| T8 render, report and skill (M) | 35 min | 2.75 h |
| full in the background; round 1 with Codex (30); fix round 1 (30) | 60 min | 3.75 h |
| round 2 with Codex (25); fix round 2 (30) and its own review (20); verifier (15) | 90 min | 5.25 h |
| **total** | **about 5.25 h, of 8 h** | |

- **What the total is.** An estimate from S4's, S5's and S5b's measured figures, not a measurement of these tasks.
- **It fits, with about 2.75 h to spare at the estimate.** The range is about 3.8-7.6 h: the low end takes the
  fastest measured figure for each step and no fix round 2; the high end takes 55 min for every task, S5b's 1.9 h for
  the review and three fix rounds plus 30 min more, and one task retry (about 45 min).
- **What an overrun costs.** S7 runs tonight after S6 merges, so every hour past the estimate moves S7. If the run is
  past 6.5 h when round 2 ends, the lead skips fix round 2, files round 2's findings as the brief in step 5, and runs
  the verifier; a fail-open finding left open makes the verifier say NOT READY, for the check-in to decide.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T2 | M | - | M2 | Interface: RUN_FOLD_FIXUPS, health, FOLD_FIXUPS, the help line, docs, fixtures, mocks, release notes |
| T4 | M | T2 | M2 | Raw git rebase refused in a run for every kit; hawthorne fold * in the overlay only with on |
| T6 | L | T2 | M2 | hawthorne fold: the start record, R4's refusals, rebase -i, the identical-tree check, reset, JSON record |
| T8 | M | T6 | M2 | The fold in the run Markdown and the morning report with an undo step; the skill's lines; known limits |
| T10 | S | - | M2 | S6b: fix round 3, a worktree's git dir must point back at it (H1, H3), D-3 A |
| T12 | S | - | M2 | S6c: fix round 6, the fold's two listings end with the producer's status (R6-1, R6-2), D-5 A |

Critical path: T2 → T6 → T8, then the review. T4 is off it: it shares no file with T6 or T8, so it can park without
holding them up, but Hawthorne still runs it second, in index order.

```mermaid
graph TD
  T2["T2 interface (M)"] --> T4["T4 forbidden entry and overlay rule (M)"]
  T2 --> T6["T6 the verb and the start record (L)"]
  T6 --> T8["T8 render, report, skill (M)"]
  T4 --> W["review: round 1 + Codex, fix round, round 2 (D-3 A), fix round's review, verifier"]
  T8 --> W
  W -.-> S7["S7: core-enable-personal and release-0-6-0 (tonight)"]
```
