# core-status-people: plan

Stage S5 of the campaign core-0-4-0 (piece e: C-11, C-12, C-19; shipping in 0.5.0). One unattended Hawthorne run of
at most 8 h, from main at `4cc7cfc` (S4 merged), covering, in this order, core-pipeline-places T11 (that spec's D-10 A),
this spec, and release-0-5-0.
Inputs: requirements.md (R1-R20, milestones M1-M2), design.md, tasks.md (T1-T8), decisions.md (D-1, decided A: C-19's
floor is on for every kit), campaign.md (S5's exit criteria, Delegation), repo D-1, and `moab journal core-0-4-0`. The
code was read on main at `4cc7cfc`; every line reference below is from there.

## Open questions

None. D-1 is decided (A), and nothing below needs the user before prep. The plan's own readings are listed under
"Settled" so the reviewer can check them.

**Settled by the spec, the code, a decision or a precedent (noted so nobody asks again):**
- *Folded ids (core-config-trust D-1 A; core-pipeline-places did the same).* tasks.md's test-only T1, T3, T5 and T7
  are the test-writer steps of T2, T4, T6 and T8, with the same files. Each id gets a `test(Tn)` commit, then a
  `feat(Tn)`. The Task index lists T2, T4, T6 and T8.
- *The three S5 ship branches stack (release-0-4-0 D-4 A, S3; repo D-1's context: leads stack by hand until its
  `- Stack:` bullet exists, and `lib/moab/` has none yet).* `moab prep` cuts each spec's branch from main
  (`lib/moab/stage.sh:137`), and `hawthorne next` gives no `from` inside a stage. So the lead cuts
  `ship/core-0-4-0-s5-core-status-people` from `ship/core-0-4-0-s5-core-pipeline-places` (after T11's wrap-up), and
  `ship/core-0-4-0-s5-release-0-5-0` from this spec's branch (after its wrap-up). Reasons:
  - T11 and this spec share `bin/kit-info`, `lib/hawthorne/run.sh`, `skills/hawthorne/SKILL.md` and `ADAPTER.md`;
  - the release must describe, and release-check must build, all of S4 and S5 (campaign.md S5).
  The lead records it in the journal at the first task, as S3 did. The reviewer diffs this spec against T11's branch
  head, not against main.
- *Mock values (R16's scratch-copy clause).*
  - `USER_LABEL=demo-user` in the web mock would fail the locked `tests/test-status-decision-unblocked.sh:179-182`, which
    runs `decision answer` with `$CORE/tests/mocks/web/kit/adapter.conf` itself and wants `**Answer (user):**`. So the
    web mock gets `USER_LABEL=user` (the default, written out, as S4 wrote out `SPECS_TRACKED=yes`), and tests append
    `USER_LABEL=demo-user` in scratch copies (the last line wins for an `s` key).
  - `CHECK_WORKSPACE_REPOS=on` goes in the workspace mock as R16 says. It is appended by T6, not T2, because the value
    only does something once T6's code lands, and T6 is the task that runs the locked workspace `--check` tests with it:
    `tests/test-kit-common.sh:323-327` (wants exit 0 at a workspace root), `tests/test-verify-workspace.sh:180-229` and
    the workspace suite of `tests/test-status-decision-unblocked.sh`. None of them has a spec without a status file
    (R8), so none is expected to change.
- *Byte-identical, read strictly (R2, R12, the campaign's "decision output is byte-identical").* No field is added to
  any `--json` output, and no line to any screen, for a log with no new label, no legacy entry and no `[ask:]` tag.
  The views work out who answered, and the `ask` tag, only where an output needs it, and add a field only when it is
  set. The report and the views name who answered only when it isn't the user or a run, so the user's and Hawthorne's
  lines stay as 0.4.0 prints them (R4's "show the name").
- *The reference for "as 0.4.0" is a fixture,* as core-pipeline-places T9 did for the morning report. T4's
  test-writer renders it from the code as it is when T4 starts (0.4.0 plus T11 and T2, neither of which changes a
  kit-status output) on a fixed scratch log, with `KIT_STATUS_NOW` fixed and paths replaced by fixed words. T6 and T8
  compare against it too. Tests must not need git history, so they can't diff against `v0.4.0`.
- *Where the parse is.* The decision header and `**Status:**` parse is `dec_parse` (`lib/status/decisions.sh:12-27`),
  not `view.jq` as design §1 says. So the legacy `**Status:** decided <date> (<opt>)` date (R3) goes there, and the
  report picks it up (`lib/status/report.jq:25` keeps only entries with a `decided` date). The `ask` parse (R12) goes
  there too, and the question text drops the tag as it drops `[blocks:]` and `[reversible:]` (`:20`).
- *A bad `USER_LABEL`* writes `user` (design's failure table) as well as failing health (R1). The writer checks the
  pattern itself; it never writes a label the reader would refuse.
- *The floor's parse (design §3), as the locked stub writes briefs* (`tests/stub-claude.sh:31-43`):
  - `Confidence:` is read in any case, with trailing punctuation dropped: the stub writes `Confidence: medium.`;
  - the answer's option is the first capital letter after `Option:`;
  - a deferral option is an `Options:` line written `(X. …)`, or whose text after `X. ` starts with `defer`, in any
    case;
  - every check runs on the brief file and again on the logged entry (`lib/hawthorne/run.sh:612-613`), as
    reversibility does.
  The stub's in-rules brief (`Recommendation: A … Confidence: medium.`, `Option: A`, no deferral, no tag) passes. Its
  out-of-rules brief is still refused on reversibility (`[reversible: no]`), before the floor. `stub-claude.sh` is the
  only caller of `hawthorne decide` in `tests/` (re-checked on `4cc7cfc`, R20), so no locked edit is needed.
- *"Which repos the plan's tasks touch" (design §2, R7).* The status file has no `owns`, so `check_tasks_ws` reads
  `plan.md`: a repo is touched when the plan names a path under it, written as its path from the workspace root
  followed by `/`. A repo the plan never names is never required to have the ship branch. With none named, no branch
  check runs.
- *`check_phase` at a workspace root (R7: "file checks once, at the root").* Its file checks (requirements.md, plan.md,
  the review and evidence files, the links) run at the root. Its git lines (`base_ref "$MAIN"`, `rev-list`,
  `lib/status/check.sh:87-89`) can't run there, because the root isn't a repo. They run per repo, and `ahead` is the
  sum over the repos that have the ship branch.
- *Design §2's stamp claim, checked against `check.sh` as asked.* It needs no change for R7, but not for design's
  reason. `check_verify` returns early at a workspace root (`lib/status/check.sh:151`), because `current_branch`
  prints `workspace` there (`lib/status/store.sh:106`). So the per-spec stamp check never runs in a workspace, in
  0.4.0 or after T6. That isn't in R7 (see Needs attention 4).
- *Production actions:* none. Nothing is deployed, migrated or published, and no hosted database is involved.

## Needs attention

1. **Stacking (Settled) is the lead's to do by hand.** It is the first thing at this spec's first task:
   `git switch -c ship/core-0-4-0-s5-core-status-people ship/core-0-4-0-s5-core-pipeline-places`, not `<base>`. The
   user merges the three branches in order, or only the release branch, which holds all three.
2. **C-19 changes two default renders, on purpose** (D-1 A; the campaign's stated exception). R14's text in
   `skills/decide/SKILL.md` and `skills/hawthorne/SKILL.md` is for every kit. So:
   - T8's implementer updates those four lines of `tests/fixtures/render-0.4.0.sha256` (two skills on two mocks) in its
     `feat(T8)` commit, and notes the change in the file's header comment. The header asks for exactly this ("a later
     spec that changes a source … updates this file in the same commit");
   - no other line of that file changes. T11 and T2-T6 change no default render;
   - the reviewer checks `git log -p` on the fixture, and that the render diff against T11's branch is only the floor's
     text.
3. **No `tests/test-decide*.sh` exists** (R20 and tasks.md T4 name them). The log format is pinned by
   `tests/test-status-*.sh`, `tests/test-contract.sh` and `tests/test-moab.sh`, through the stub.
4. **Found while planning, outside R7, left as it is:** in a workspace, `--check`'s per-spec stamp check never runs
   (Settled). It's a candidate for a later release, not a task tonight.
5. **Design references, re-checked on `4cc7cfc`:**
   - `cmd_dec_answer`'s label is `lib/status/decisions.sh:168`, and Hawthorne's is `:172` (as design says);
   - the decided-entry check is `lib/status/check.sh:130`. The workspace skip is `:165` (in `check_one`) and the note
     is `:185`;
   - `cmd_decide` is `lib/hawthorne/run.sh:581-617`, not `:525-563`. Reversibility and risk are `:596-605`, and the
     logged-entry check is `:612-613`;
   - the run guard's `decision answer` rule is `lib/hawthorne/policy.sh:73`, not `:66`;
   - "waiting on you" is `lib/status/view.jq:116-118` (`next_action`) and `lib/status/render.jq:37,43`;
   - `--help` ranges: `kit-status` is `2,34` (`bin/kit-status:51`) and `hawthorne` is `2,29` (`bin/hawthorne:51`),
     both named in AGENTS.md:30-31.
6. **For the review, these readings are the plan's, not the spec's:** the web mock's `USER_LABEL=user`; the
   workspace mock's line moving to T6; showing a name only for someone else; `plan.md` paths as "repos the plan
   touches"; `check_phase`'s per-repo git lines; and the floor's parse. C-19's extra round takes the floor and the
   `[ask:]` routing together.
7. **e2e: no e2e task.** `kit-info slots e2e` gives the kit's Playwright slot, which is for UI and HTTP journeys. This
   spec changes command-line output, a check and a run rule. Each test drives `$CORE/bin/*` end to end on scratch
   repos and workspaces.
8. **Two `agent-verify` runs in one checkout wipe each other's logs** (journal, S3). Nobody starts a second one in the
   main checkout during the run.

## How the plan is built

- **One package.** `agent-verify paths` shows one root and no `package.json`. `fast` is `EXTRA_FAST_CMD`, which is
  `tests/run.sh`: every `tests/test-*.sh` in parallel (D-5 A), then shellcheck 0.11. With 172 files, allow about 5-6
  min.
- **Verify lines.** Each task's verify is its own test files, then `agent-verify fast`, once (it's the hawthorne
  skill's step-5 `fast`). No task runs `full`. The lead runs `agent-verify full` on the ship branch after T8, in the
  background, while the reviewer reads.
- **Tests first, inside each id (D-1 A of core-config-trust).**
  - The test-writer writes only the files under *tests*, and commits them as `test(Tn): …`.
  - The implementer writes only the files under *code*, and commits them as `feat(Tn): …`.
  - A wrong test goes back to the test-writer, as a new file: once committed, a test is locked.
- **Order: T2, T4, T6, T8, all serial.** T4 and T8 share `lib/status/decisions.sh`, `view.jq` and `report.jq`; T4 and
  T6 share `lib/status/check.sh`; T6 and T8 may both change AGENTS.md:30-31. tasks.md puts C-19 last for its extra
  review round. Hawthorne runs one foreground task at a time, in index order.
- **Frozen here:**
  - every existing `tests/test-*.sh`, plus `tests/lib.sh`, `tests/run.sh` and `tests/stub-claude.sh`;
  - every existing mock line;
  - `hooks/`, `lib/hawthorne/policy.sh` (R5 is a test, not a change), `lib/kit-rules.sh`, `lib/kit-common.sh`,
    `lib/common.sh` (T11's), `lib/hawthorne/session.sh`, `overlay.sh` and `report.sh`;
  - `lib/install/`, `lib/moab/`, `lib/verify/`, `lib/stacks/`, `bin/agent-verify`, `bin/kit-info` outside
    `cmd_health`, `tools/`, `rules/`, `templates/` and `agents/`.

  A task that needs anything else stops and reports it.
- **Rules for every task (R19, as core-config-trust R27-R29):**
  - A new test file is mode 100755 (`git ls-files -s`) and `shellcheck -x -S style` clean (0.11, SC2329 and SC2154
    included) from the repo root before its first commit. It holds no run of twelve digits: write `touch -d @<epoch>`.
  - Tests source `tests/lib.sh` and call the core by path (`$CORE/bin/kit-status`, `$CORE/bin/kit-info`,
    `$CORE/bin/hawthorne`, `$CORE/hooks/…`). They use both mocks, through scratch copies under `$WORK`. Aim for under a
    minute per file.
  - Pin only what you depend on. Never pin `KA_KEYS`' length, a `--help` range, line counts or the whole health output.
  - A test that reads `docs/specs/` skips without `$CORE/docs/specs`, printing `# SKIP` (R18; release-0-4-0 brief 3).
  - The test-writer checks its cases against a throwaway reference in `$TMPDIR`, built with `cp -R` and the file tools,
    one plain command per call (journal: a run's gate refuses compound commands from subagents). The lead copies the
    reference patch to `.agent/tmp/` for the implementer.
  - Scratch repos' branch is never named `main` (journal: a run's guard refuses `git commit` there).
  - Capture first, then grep; never `cmd | grep -q` under `pipefail`. Never `while … done < <(cmd)` where an empty
    result would mean "allow" (AGENTS.md Traps).
  - Synthetic data only: `demo-user` and made-up names like `Pat` in legacy entries. No test, fixture or commit message
    names a deploy command, an env file in a command line, git's hook-skipping flag or one of the user's Moab commands
    (CLAUDE.local.md, journal S2b). A commit message never holds the letters "-n" as an option (journal S2b). Write
    such fixtures with the file tools, and pass such brief text with `--file`.
  - Commit named paths only (`git add <files>`), never `-A`.

## Tasks

### T2: The interface: two keys, health, docs, fixtures, the web mock, release notes (tasks.md T1 + T2)
- verify: `bash tests/test-kit-info-status-people.sh && agent-verify fast`
- goal: register `USER_LABEL` and `CHECK_WORKSPACE_REPOS` at 0.4.0's behaviour, FAIL health on a bad value of either,
  and document both
- requirements: R1 (the key and health), R6 (the key), R9, R16, R17 (no header changes here), R18, R19, R20. D-1 A (no
  opt-out key)
- size: M (about 150 lines: a test of about 90; 2 `KA_KEYS` rows; about 10 health lines; about 20 ADAPTER.md lines; 2
  MIGRATION.md rows; 4 fixture lines; 1 mock line; about 15 release-note lines)
- milestones: M2
- owns:
  - tests (test-writer): `tests/test-kit-info-status-people.sh` (new). The cases:
    - with no adapter, `kit-info get` and `--json` give `user` and `off`;
    - the web mock reads back `USER_LABEL=user` from `adapter` (Settled). A scratch copy with `USER_LABEL=demo-user`
      appended reads that back. A scratch workspace copy with `CHECK_WORKSPACE_REPOS=on` reads back `on`;
    - health FAILs for `USER_LABEL` values `a b`, `Pat, 2026-11-29`, `9lives`, `-x`, the empty string written out, and
      a 33-character name. It has no FAIL for `user`, `demo-user`, `Pat.Q_1` or a 32-character name;
    - health FAILs for `CHECK_WORKSPACE_REPOS=yes`, and has no FAIL for `off` or `on`;
    - both mocks as committed are health-clean (no new FAIL or WARN line);
    - MIGRATION.md's `## New adapter keys` has both rows with `(0.5.0)` and the defaults `user` and `off`;
    - ADAPTER.md names both keys, says the label is written into `decisions.md`, and names neither
      `HAWTHORNE_DECIDE_FLOOR` nor an opt-out (D-1 A);
    - `docs/specs/core-status-people/release-notes.md` exists, names both keys, the `[ask: <who>]` tag, and C-19's
      floor as a tightening for every kit. This case runs only when `$CORE/docs/specs` exists, and otherwise prints
      `# SKIP` (R18).
  - code (implementer):
    - `lib/adapter.sh`: design §4's two rows, next to the other kit-status keys. No `KA_FUNCTIONS` change;
    - `bin/kit-info`: two value checks in `cmd_health` only, next to `SPECS_TRACKED`'s, with R1's pattern written once;
    - `ADAPTER.md`: the rows, and one line that the label ends up in a tracked log;
    - `MIGRATION.md`: two `## New adapter keys` rows, each `(0.5.0)`;
    - `tests/fixtures/kit-info-defaults.tsv` and `tests/fixtures/kit-info-full.tsv`: two lines each, at the `KA_KEYS`
      positions;
    - `tests/mocks/web/kit/adapter.conf`: `USER_LABEL=user`, appended (`git diff` shows one `+` line);
    - `docs/specs/core-status-people/release-notes.md` (new): a CHANGELOG line each for C-11, C-12 and C-19, marked
      0.5.0, C-19's naming it a tightening for every kit (D-1 A). T8 finishes it.
- deps: none (in S5 it runs after core-pipeline-places T11, on the stacked branch; see Settled)
- before committing, these locked suites must pass unchanged:
  - `tests/test-kit-info.sh`, `test-migration.sh`, and every `tests/test-kit-info-*.sh` (`config-trust`,
    `pipeline-places`, `stamp-dir`, `stamp-trust`, `verify-kit`);
  - `test-pipeline-keys.sh`, `test-install-keys.sh`, `test-verify-keys.sh`, `test-kit-hooks-keys.sh`,
    `test-steps-docs.sh` and `test-slots-kit-info.sh` (they read the fixtures and `KA_KEYS`);
  - `test-install-mocks.sh` (both mocks health-clean), `test-install.sh`, `test-install-check.sh` and
    `test-kit-hooks-health.sh`;
  - `test-status-decision-unblocked.sh` (the web mock's adapter, used as is: Settled);
  - `test-release-files.sh` and `test-clean.sh`.
- risk: medium. `lib/adapter.sh` is the shared interface and a risk path, and the web mock feeds about 100 locked
  tests. A mock value that changes one of them is caught here.

### T4: Who answered: the label written, the legacy forms read (tasks.md T3 + T4)
- verify: `bash tests/test-status-answer-label.sh && agent-verify fast`
- goal: `decision answer` writes `**Answer (<USER_LABEL>):**`, byte for byte as 0.4.0 at the default; `--check`, the
  views and the report read any allowed label, the legacy `(name, date)` form and a bare `**Status:** decided <date>
  (<opt>)` line as decided; the run guard still refuses the lead's `decision answer`
- requirements: R2, R3, R4, R5, R19, R20
- size: M (about 200 lines: a test of about 130 and a reference fixture of about 30; about 45 lines across
  `decisions.sh`, `check.sh`, `view.jq` and `report.jq`)
- milestones: M2
- owns:
  - tests (test-writer):
    - `tests/fixtures/status-decisions-0.4.0.txt` (new): on a fixed scratch spec in the web mock, with a fixed log, a
      fixed `KIT_STATUS_NOW` and paths replaced by fixed words, the output of `kit-status <slug>`, `--line`, `--json`,
      `decision list <slug>`, `decision list <slug> --json`, `decision show <slug> D-1`, `report` and
      `--check <slug>`, and the log after one `decision answer`. Rendered from the code as it is when T4 starts
      (Settled).
    - `tests/test-status-answer-label.sh` (new). The cases:
      - R2: with `USER_LABEL` unset, every output above and the answered log equal the fixture, byte for byte, on both
        mocks;
      - R2: with `USER_LABEL=demo-user` (scratch copy), the entry carries `**Answer (demo-user):**`, and nothing else in
        the log differs from the default's;
      - with a bad label (`a b`), the entry carries `**Answer (user):**` (Settled);
      - R3: a log holding `**Answer (Pat):**`, `**Answer (Pat, 2026-11-20):**` and `**Answer (Pat Q, via chat):**`
        entries, and a `**Status:** decided 2026-11-21 (B)` entry with no `**Decided:**` line:
        - `--check` has no MISMATCH for any of them;
        - each shows as decided in `decision list --json`, with the date. The bare-status entry gets 2026-11-21;
        - each is in `report`'s "done" lines;
      - R3, the other side: `**Answer ():**`, `**Answer (9x):**` and `**Answer (Pat, 2026-11-20:**` (no closing
        parenthesis) are still "decided, but has no recorded answer";
      - R4: `user` and the `USER_LABEL` in force read as the user, and `hawthorne`, `Hawthorne` and `HAWTHORNE` as a run.
        `Pat` is shown by name where an output names who answered, and the user and a run are not (Settled);
      - R5 (F-17), on both mocks with `USER_LABEL=demo-user`: `$CORE/hooks/hawthorne-guard.sh`, fed
        `kit-status decision answer <log> D-1 --status decided --answer-file <f>` in a scratch run (as
        `tests/stub-claude.sh`'s `guard` does), exits 2. `kit-status decision list` is allowed. `lib/hawthorne/policy.sh`
        holds no `Answer (user)` and no `USER_LABEL` (a captured grep);
      - this test reads no `docs/specs/` of the core.
  - code (implementer):
    - `lib/status/decisions.sh`: the label from `ka_get USER_LABEL`, checked against R1's pattern (`:168`); one shared
      answer ERE (design §1), beside `dec_parse`; in `dec_parse`, the legacy status line's date when there's no
      `**Decided:**`; who answered, worked out where an output needs it (Settled: no new `--json` field by default);
    - `lib/status/check.sh`: `check_decisions`' answer line only (`:130`), using the shared ERE;
    - `lib/status/view.jq` and `lib/status/report.jq`: the ERE passed in with `--arg`, and the name of someone other
      than the user or a run.
- deps: T2
- before committing:
  - every `tests/test-status-*.sh` (`decision-answer-stderr`, `decision-by-hand`, `decision-large-log`,
    `decision-unblocked`, `report-adjacent-ids`, `handoff`);
  - `test-contract.sh` and `test-moab.sh` (slow: they run real Hawthorne nights on both mocks, and the stub's decide
    writes through `decision answer`; start `test-moab.sh` first), `test-hawthorne-report-redaction.sh`,
    `test-steps-report.sh`, `test-steps-report-edges.sh` and `test-locks.sh`;
  - T2's `test-kit-info-status-people.sh`.
- risk: medium. The log is what every `/decide` and every morning report reads. The reader only widens, and the guard
  isn't touched (R5 pins that).

### T6: Workspace checks: `--check` runs its git checks in each repo (tasks.md T5 + T6)
- verify: `bash tests/test-status-check-workspace.sh && agent-verify fast`
- goal: with `CHECK_WORKSPACE_REPOS=on` in a workspace, `--check` runs its file checks at the root and its git checks
  in each repo, finds a task's commits in any repo, and reports a ship branch missing from a repo the plan touches;
  `off` is 0.4.0's output byte for byte
- requirements: R6, R7, R8, R17 (if the header changes), R19, R20
- size: M (about 190 lines: a test of about 120 and a reference fixture of about 10; about 60 lines in
  `lib/status/check.sh`; 1 mock line)
- milestones: M2
- owns:
  - tests (test-writer):
    - `tests/fixtures/status-check-ws-0.4.0.txt` (new): `--check` and `--check <slug>` on a fixed scratch workspace
      (three repos, one spec with a plan touching two of them, and a second spec with `plan.md` but no status file),
      with `off`, from the code as it is when T6 starts, paths normalized.
    - `tests/test-status-check-workspace.sh` (new), on scratch copies of `tests/mocks/workspace`. The cases:
      - the workspace mock as committed reads back `CHECK_WORKSPACE_REPOS=on` from `adapter`;
      - R6: with `off`, both outputs equal the fixture, and the "git checks not run" note is there;
      - R7, with `on`:
        - `feat(T1)` committed only in `src/pkga` and `feat(T2)` only in `src/pkgb`: both tasks are found done, with no
          MISMATCH;
        - a task marked done with no commit in any repo is a MISMATCH naming it;
        - the plan names files in `src/pkga/` and `src/pkgb/`, and the ship branch is only in `src/pkga`: one MISMATCH
          that names both repos and the branch;
        - `src/pkgc`, which the plan never names, is never asked for the branch;
        - the file checks run once: a missing `requirements.md` at the phase that needs it is one MISMATCH, not one per
          repo;
        - there is no "git checks not run" note;
      - R8: with `on`, the spec with `plan.md` and no status file is a MISMATCH, and `--check` exits 1. With `off` it is
        the note, as in the fixture;
      - R8, single repo: on a web-mock scratch with `on` appended, the same spec is a MISMATCH too. With the default,
        it's the note;
      - with `on` and no spec at all, `--check` at the root exits 0 (as `tests/test-kit-common.sh:326` wants).
  - code (implementer):
    - `lib/status/check.sh`: `check_one`'s branch for `kc_multi` with `on` (design §2), `check_tasks_ws` (the git calls
      with `git -C <repo>` over `kc_repos`, and the branch check over the repos `plan.md` names: Settled),
      `check_phase`'s git lines per repo (Settled), and `cmd_check`'s untracked-spec line (R8);
    - `lib/status/store.sh`, only if the root's branch read needs it (design §2);
    - `tests/mocks/workspace/kit/adapter.conf`: `CHECK_WORKSPACE_REPOS=on`, appended (Settled);
    - `bin/kit-status`: the `--check` header line, only if its wording changes. Then the `--help` range at `:51` and
      AGENTS.md:30-31 change in the same commit (R17).
- deps: T4
- before committing:
  - every `tests/test-status-*.sh`, `test-kit-common.sh` and `test-verify-workspace.sh` (they run `--check` at a
    workspace root of the mock), and `test-pipeline-ship.sh`;
  - `test-contract.sh` and `test-moab.sh` (the workspace mock's nights), `test-install-mocks.sh` (the mock stays
    health-clean with `on`) and `test-release-files.sh`;
  - T2's and T4's new tests.
- risk: medium. `--check` is the phase gate's reality check. The change is reads only, and `off` is the fixture.

### T8: The decide floor, the `[ask:]` tag, the skills, and the release notes' last lines (tasks.md T7 + T8)
- verify: `bash tests/test-hawthorne-decide-floor.sh && bash tests/test-status-ask-tag.sh && agent-verify fast`
- goal: `hawthorne decide` also refuses, with exit 3 and today's park step, low or missing confidence, an option other
  than the recommendation, the deferral option and an `[ask:]` naming someone else, on the brief and on the logged
  entry; the views route an `[ask: <who>]` entry away from "waiting on you"; the skills say the script owns the floor
- requirements: R10, R11, R12, R13, R14, R15, R17 (if the header changes), R18, R19, R20. D-1 A
- size: L (about 300 lines: two tests of about 200; about 45 lines in `lib/hawthorne/run.sh`; about 25 across
  `decisions.sh`, `view.jq`, `render.jq` and `report.jq`; about 20 skill lines; 4 fixture lines; about 5 release-note
  lines). It's kept whole because R10's fourth check reads the tag R12 parses, and C-19's extra review round takes
  them together. The code alone is about 100 lines.
- milestones: M2
- owns:
  - tests (test-writer):
    - `tests/test-hawthorne-decide-floor.sh` (new), on scratch copies of both mocks, with a scratch run made as
      `tests/test-hawthorne-specs-untracked.sh` makes one (preflight, then init), then `$CORE/bin/hawthorne decide …`
      called directly. The cases:
      - allowed (exit 0, the entry `decided-by-hawthorne`): a brief like the stub's, with `Confidence: medium.`,
        `Confidence: high`, and `Confidence: High`; `[ask: user]`; `[ask: <USER_LABEL>]` with `USER_LABEL=demo-user`;
      - refused (exit 3, the park step printed, nothing written to `decisions.md`, no answer recorded), one at a time:
        `Confidence: low`, no `Confidence:` at all, `Option: B` against `Recommendation: A`, the option written
        `(C. defer — …)` chosen as recommended, an option whose text starts `Defer:` chosen as recommended, and
        `[ask: Pat]`;
      - R10's last line: a brief already logged as open with `Confidence: low`, passed again with the file reworded to
        `high`, is refused on the logged entry;
      - R11: 0.4.0's two refusals are unchanged: `[reversible: costly]` and `--risk high` still exit 3, with their own
        messages, before any floor message;
      - R15, both sides of the run rule in one file: every refused case above next to an allowed twin that differs only
        in the checked field;
      - the locked stub's own brief and answer, copied in, still pass, and its out-of-rules brief is still refused.
    - `tests/test-status-ask-tag.sh` (new). The cases:
      - R12: the fixed log of `tests/fixtures/status-decisions-0.4.0.txt`, with no tag, still gives every output there,
        byte for byte, on both mocks;
      - R13: an open `[ask: Pat]` entry and an open untagged one: `--line` and the detail screen count one waiting on
        you, and say `get D-<n> answered by Pat` for the other; `next` doesn't send the user to `/decide` for it alone;
        `report` names it as Pat's;
      - an open `[ask: user]` entry, and `[ask: demo-user]` under `USER_LABEL=demo-user`, count as the user's;
      - the tag stays out of the question text in `decision list`, and `decision add` accepts a header carrying it;
      - R14: on both mocks' default renders, the decide and hawthorne skills say `hawthorne decide` refuses each of the
        four, name the `Confidence:` line as required, and still pass `steps_lint` where they hold steps.
  - code (implementer):
    - `lib/hawthorne/run.sh`: `hw_brief_floor` (design §3; Settled for the parse), called in `cmd_decide` after
      reversibility and risk (`:596-605`), on the brief file and on the logged entry (`:612-613`). Nothing else in the
      file;
    - `lib/status/decisions.sh`: the `ask` parse in `dec_parse`, and the tag left out of the question;
    - `lib/status/view.jq`: "waiting on you" (`next_action`, `:116-118`) counts only open entries with no `ask`, or the
      user's;
    - `lib/status/render.jq` and `lib/status/report.jq`: `get D-<n> answered by <who>`;
    - `skills/decide/SKILL.md`: section 6, "What an overnight run decided", says the script refuses the four, and that
      the brief's `Confidence:` line is required;
    - `skills/hawthorne/SKILL.md`: "Decide or park" (`:164-185`) only. T11 changes task step 3; this task doesn't touch
      it;
    - `tests/fixtures/render-0.4.0.sha256`: the four sums for those two skills on both mocks, and one header-comment
      line naming this task (Needs attention 2);
    - `bin/hawthorne`: the `decide` header line, only if its wording changes, with the range at `:51` and AGENTS.md:30-31
      in the same commit (R17);
    - `docs/specs/core-status-people/release-notes.md`: the last lines.
- deps: T6
- before committing:
  - every `tests/test-hawthorne-*.sh`, `test-contract.sh` and `test-moab.sh` (start it first), every
    `tests/test-status-*.sh`;
  - every `tests/test-pipeline-*.sh` (the fixture and the skill renders), every `tests/test-install-*.sh`,
    `test-install.sh`, `test-slot-templates.sh` and `test-steps-docs.sh`;
  - `test-release-files.sh` and `test-clean.sh`;
  - T2's, T4's and T6's new tests, and core-pipeline-places T11's `tests/test-pipeline-places-review-s4-r2.sh`.
- risk: high. It tightens a run rule (campaign: C-19 gets one more review round). A floor that refuses the stub's
  in-rules decide would park every in-rules question in every kit. A parse that can be worded around fails open,
  which is why the logged entry is checked too.

### T10: Land fix round 3 as built (tasks.md T10; S5b)
- verify: `bash tests/test-status-people-review-s5-r3.sh && agent-verify fast`
- goal: review round 3's R3-1 and R3-2 closed on main: the `Confidence:` key counts only after the line start,
  whitespace, `*`, `(`, `[` or `>` (one `_` may follow), in `hw_brief_floor` and in `dec_lint`, and every value on the
  two lines is checked
- requirements: R10, R11. D-4 A
- size: S (no new code: two cherry-picks, about 250 lines with the test of 223 cases)
- when: added at S5's check-in (D-4 A), first in S5b (campaign D-14 A), on main after S5's merge (D-15 A).
- how: `git cherry-pick -n c55e0b9`, commit as `test(T10): only a whitelisted boundary makes the Confidence field`;
  then `git cherry-pick -n 131cc39`, commit as `feat(T10): a whitelisted boundary for the Confidence field, every
  value checked`. The subjects keep `kit-status --check` whole. Both commits sit on `worktree-agent-a46d801a7ab87a812`,
  which the morning cleanup keeps. A conflict parks the task: the commits were cut from the S5 branch at ab42b51, which
  is in main after S5's merge, so none is expected.
- if `git cherry-pick` is denied (it isn't in the run's overlay, so auto mode's classifier reviews it; added at S5's
  check-in): don't park. Read each commit's files with `git show <sha>:<path>` and write them with the file tools,
  byte for byte: the test-writer writes `tests/test-status-people-review-s5-r3.sh` from c55e0b9 (then `chmod 755`, and
  `git ls-files -s` shows 100755 after `git add`), the implementer the other three files from 131cc39. Before each
  commit, `git diff <sha> -- <its paths>` must print nothing. Commit under the same two subjects. A difference that
  won't go away parks the task.
- what the check-in found (D-4's "what would change it"): the implementer's `git reset --soft` dropped one allowed case,
  `[Confidence: medium]`. Under 131cc39 its value reads `medium]`, so the brief is refused: a false refusal that fails
  closed, not a fail-open (checked on 131cc39's `hw_conf_present` and `hw_confs`). T12 names it as a known limit.
- owns: the four files tasks.md T10 lists. Nothing else.
- deps: none (S5 merged)
- before committing: every `tests/test-hawthorne-*.sh`, `tests/test-status-people-review-s5-r*.sh`, `test-contract.sh`.
- risk: high (it tightens the floor's key), reviewed in round 4 with T12.

### T12: Round 2's finding 2: a reason that names another option is no longer refused (tasks.md T11 + T12; S5b)
- verify: `bash tests/test-status-people-review-s5b.sh && agent-verify fast`
- goal: the floor refuses a recommendation only when another letter is joined to its leading letter as a second choice
  (`A or B`, `A/B`, `A and B`, `Option A or Option B`, `A, B`, `A & C`); a reason that mentions another letter, an id
  such as `C-19`, `plan B` or `B-tree` is decided as on main. The Option field keeps its full scan
- requirements: R10, R11, R15. D-4 A
- size: M (about 150 lines: a test of about 120; about 10 lines in `lib/hawthorne/run.sh`; about 15 release-note lines)
- when: second in S5b, after T10.
- owns:
  - tests (test-writer): `tests/test-status-people-review-s5b.sh` (new), on scratch copies of both mocks with a scratch
    run made as `tests/test-hawthorne-decide-floor.sh` makes one. The cases are tasks.md T11's, each refused case next
    to an allowed twin (R15). It copies finding 2's repro forms from
    `docs/proposals/core-status-people-review-s5-r2.md` and never calls the untracked repro scripts.
  - code (implementer): `lib/hawthorne/run.sh`: the Recommendation scan in `hw_brief_floor` takes finding 2's
    pattern in place of `hw_names_other "$rectext" …`; `docs/specs/core-status-people/release-notes.md`: Known limits
    for round 2's findings 3-8, R3-3, and the narrower boundary set of T10 (`[Confidence: medium]`,
    `smaller.Confidence: high`, both refused).
- deps: T10
- before committing: as T10, plus T10's test.
- risk: high: it narrows a refusal in a run rule (AGENTS.md: a fix round touching a guard gets its own review).
- wrap-up (the stage's, not a task): `agent-verify full`, then round 4, one guard review of T10 and T12 together with
  the Codex second opinion. Under D-13 A, only a finding that fails open against main gets a fix, in one fix round
  with its own review; anything else is a 0.5.0 known limit. Then the verifier, before release-0-5-0 T2.

## S5b, and its budget

| step | estimate | running total |
|---|---|---|
| start: approval to the first task | 15 min | 0.25 h |
| T10 (S: two cherry-picks, the locked suites, one `fast`) | 20 min | 0.6 h |
| T12 (M: test-writer, implementer, the locked suites) | 40 min | 1.25 h |
| wrap-up: full, round 4 with Codex, a fix round if one fails open, verifier | 60 min | 2.25 h |
| release-0-5-0 T2, its review, T3 (release-check in the background), the verifier | 75 min | 3.5 h |
| **total** | **about 3.5 h** (range 2.5-5 h; a fix round and its review is the high end) | |

It's an estimate from S4's and S5's measured figures (S5: 5.8 h for 8 tasks and 4 review rounds), not a measurement.
S6 waits on S5b's merge, so every hour here moves S6 and S7.

## S5's exit criteria, and what proves each

| # | criterion (campaign.md, S5) | proved by |
|---|---|---|
| 1 | core-pipeline-places T11 done, with a new test file, round 2's repros, the in-place HEAD check, `SPECS_TRACKED=yes` unchanged, and a guard review | core-pipeline-places plan.md T11; its wrap-up (reviewer and Codex, one guard round) |
| 2 | every core-status-people and release-0-5-0 task done; `tests/run.sh` passes with shellcheck run | each task's `agent-verify fast`; the lead's `agent-verify full` after T8; release-0-5-0 T2's `agent-verify full` |
| 3 | `USER_LABEL` unset: decision output byte-identical to 0.3.2; legacy entries pass `--check` and show in the report | T4 (the 0.4.0 fixture, legacy entries); the verifier also runs the fixture's scenario with `v0.3.2`'s `kit-status`, and lists any difference |
| 4 | `CHECK_WORKSPACE_REPOS=on`: per-repo commits, a missing branch is a MISMATCH; `off` as 0.3.2 | T6 (the fixture, the three-repo scratch); the verifier's `v0.3.2` run, as in row 3 |
| 5 | `hawthorne decide` refuses the four, on both mocks | T8 (`test-hawthorne-decide-floor.sh`) |
| 6 | review with the Codex second opinion, and C-19 one more round | this spec's wrap-up after T8, not a task |
| 7 | VERSION, CHANGELOG and MIGRATION for 0.5.0 | release-0-5-0 plan.md T2 |
| 8 | release-check passes, and the tarball is built | release-0-5-0 plan.md T3 |

## Night

S5 has 8 h (campaign Budget). These figures are measured, from the runs' JSON in `.agent/hawthorne/` in the main
checkout:
- S4 (`run-20261128T222830Z`): 4.03 h in all. 17 min from start to the first task. Tasks: T2 M 37 min, T3 M 14, T5 L
  44, T7 L 35, T9 L 40, T10 S 10. The wrap-up (full, reviewer and Codex, one fix round, C-6's guard round, verifier)
  took 61 min;
- S3's release-0-4-0: 24, 15 and 12 min, and its release-check about 5.5 min wall (journal);
- earlier wrap-ups: 0.8 h (S1), 0.85 h and 2.3 h (S2), 1.3 h (S3).

Each task figure includes the test-writer, the implementer, the locked suites and one `fast` (about 5-6 min).

| step | estimate | running total |
|---|---|---|
| start: approval to the first task (S4: 17 min) | 15 min | 0.25 h |
| core-pipeline-places T11 (M; `test-moab.sh` before committing) | 35 min | 0.8 h |
| T11's wrap-up: full in the background, reviewer and Codex as its one guard round, verifier; no fix round | 40 min | 1.5 h |
| T2 interface (M; S4 T2 37) | 35 min | 2.1 h |
| T4 who answered (M, with a fixture; S4 T7 35) | 35 min | 2.7 h |
| T6 workspace checks (M) | 35 min | 3.25 h |
| T8 decide floor and tag (L; S4 T5 44) | 45 min | 4.0 h |
| this spec's wrap-up: full, reviewer and Codex, one fix round, C-19's extra round, verifier (S4 61 min) | 65 min | 5.1 h |
| release-0-5-0 T1, T2, the review of T2, T3, and its verifier (release plan.md, "Night") | 95 min | 6.7 h |
| **total** | **about 6.7 h, of 8 h** | |

- **What the total is.** It's an estimate from S3's and S4's measured figures, not a measurement of these tasks. S4
  did 6 tasks and 2 review rounds in 4.0 h. S5 has 8 tasks (12 ids, counting the folded test-writer steps), 4 review
  rounds (T11's guard round, this spec's review and C-19's round, the release's) and a release-check.
- **It fits, with about 1.3 h to spare at the estimate, but not at the high end.** The range is about 4.8-9.7 h:
  - the low end takes the fastest measured figure for each step;
  - the high end takes 45 min for every task, a fix round and a re-review for T11, S2's 2.3 h wrap-up for this spec,
    and one task retry (about 40 min).
- **What an overrun costs.** The release runs last. If the run is past 6 h when this spec's wrap-up ends, the lead
  still takes release T1 and T2. T3 (release-check and the tarball) is the part the morning can finish, as S3's
  release-0-4-0 plan allowed. C-19's extra round is what the budget protects, and it never gives way to the release.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T2 | M | - | M2 | Interface: USER_LABEL, CHECK_WORKSPACE_REPOS, health, docs, fixtures, the web mock, release notes |
| T4 | M | T2 | M2 | Who answered: the label written; any label, the legacy form and a bare decided status read as decided |
| T6 | M | T4 | M2 | Workspace checks: --check runs git checks per repo under CHECK_WORKSPACE_REPOS=on; off as 0.4.0 |
| T8 | L | T6 | M2 | Decide floor (confidence, recommendation, deferral, ask) in hawthorne decide; [ask:] routing; skills |
| T10 | S | - | M2 | S5b: land fix round 3 (R3-1, R3-2) by cherry-pick, D-4 A |
| T12 | M | T10 | M2 | S5b: round 2's finding 2, a reason naming another option no longer refused; known limits |

Critical path: T2 → T4 → T6 → T8, all of it. In S5 the whole spec also waits on core-pipeline-places T11 and its
guard round (the spec order and the stacked branch), and release-0-5-0 waits on all of it.

```mermaid
graph TD
  P["core-pipeline-places T11 and its guard round (S5, first)"] -.-> T2
  T2["T2 interface (M)"] --> T4["T4 who answered (M)"]
  T4 --> T6["T6 workspace checks (M)"]
  T6 --> T8["T8 decide floor and ask tag (L)"]
  T8 --> W["wrap-up: full, review + Codex, C-19's extra round, verifier"]
  W -.-> R["release-0-5-0 T1, T2, T3"]
```
