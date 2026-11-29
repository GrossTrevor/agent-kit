# core-pipeline-places: plan

Stage S4 of the campaign core-0-4-0 (piece d: C-6, C-7, C-8; shipping in 0.5.0). One unattended Hawthorne run of at
most 8 h, starting tonight (2026-11-28) from main at `47e2c77`, with 0.4.0 merged.
Inputs: requirements.md (R1-R26, milestones M1-M2), design.md, tasks.md (T1-T10), decisions.md (D-1, decided A),
campaign.md (S4's exit criteria, Delegation), and `moab journal core-0-4-0`. The user approved the spec as written
today, with its four assumptions. The code was read on main at `47e2c77`; every line reference below is from there.

## Open questions

Three briefs. Brief 1 blocks the night; briefs 2 and 3 can safely take their defaults, and the plan is written to
each brief's recommendation. They aren't in the log: the lead files each one (`kit-status decision add
core-pipeline-places --file <brief> --by planner`), brief 1 first, which gives them their D-numbers, and the user
answers with `/decide core-pipeline-places` before `/hawthorne prep`.

### D-<n> (plan brief 1): May the user add the spec's five template names to three locked tests before tonight?   [blocks: T5, T7, T9, T10]  [reversible: yes]
**Why it matters now:** R18 and R22 put five new names in the agent and ship templates. Three locked tests accept only
today's 35 names, so T5's `fast` fails and the run parks T5, T7, T9 and T10. No agent may edit those tests
(Delegation, "Must park"; AGENTS.md, Tests D-1).
**Context:**
- The names: `AGENT_IN_WORKTREE`, `AGENT_IN_PLACE`, `AGENT_BY_PLACE`, `SPECS_UNTRACKED` (R22) and `HANDOFF_TEMPLATE` (R18).
- `tests/test-pipeline.sh:81-91` pins 35 names both ways across the eleven sources. `tests/test-pipeline-agents.sh:385-400`
  and `tests/test-pipeline-ship.sh:393-410` pin them one way (every name a source uses is in the table).
- R26 expected no locked edit. AGENTS.md: an approved edit is the user's, made at the check-in before the night.
- If the five joined test-pipeline.sh's both-ways table, it would fail between T5 and T9. A forward-only addition
  avoids that, and T5's, T7's and T9's new tests check that each name is used.
**Options:**
  A. Before prep, the user adds the five names to the forward check only, in the three files (about 6 lines). The
     35-row pin and the reverse check stay as they are. The user commits it on main.
  B. Tonight, T5, T7 and T9 do only the commands, health and init. The template text waits for S5's check-in.
  C. Defer: the run parks T5 at its first `fast`, and everything after it.
**Recommendation:** A, because it is the only option that keeps the night whole and loosens nothing beyond the five
spec'd names. Confidence: high.
  What would change it: a way to write the text without `{{KEY}}`s. There isn't one: the renderer only knows
  `{{?KEY}}` lines (`bin/kit-info:535-545`).
  If it turns out wrong: revert the six lines.
**Timeline impact:** A none (about 15 min of the user's time before prep). B: S4's criterion 2 and part of
criterion 4 move to S5 (about 1.5 h there). C: most of S4 is lost, about one more night.

### D-<n> (plan brief 2): Is S4's "render byte-identical to 0.3.2" checked against 0.4.0, as R2 and R10 say?   [blocks: S4's exit check (verifier), no task]  [reversible: yes]
**Why it matters now:** campaign.md S4's criterion 2 says 0.3.2, but R2 and R10 (approved today) say 0.4.0. 0.4.0
changed `skills/hawthorne/SKILL.md:17` for every kit (S2's `PREFLIGHT_VERIFY` sentence). So at the defaults, that file
can never match 0.3.2.
**Context:** `git diff v0.3.2 main -- agents skills rules templates` shows that one line, and nothing else.
**Options:**
  A. Test against 0.4.0 (T5's fixture). The verifier also renders `v0.3.2`'s sources on both mocks, and expects that
     one line as the only difference.
  B. Literal 0.3.2: it can't be met without reverting a 0.4.0 change.
  C. Defer: the plan uses A.
**Recommendation:** A, because it is what the approved spec says, and it still proves criterion 2's intent (the new
keys change nothing at their defaults). Confidence: high.
  What would change it: the user meant 0.3.2 on purpose.
  If it turns out wrong: the verifier's diff already shows the 0.3.2 line.
**Timeline impact:** none.

### D-<n> (plan brief 3): How does `hawthorne init` give R12's exclude step: a one-command step per repo, or an action script it writes?   [blocks: T7]  [reversible: yes]
**Why it matters now:** design §2 calls it an action-script step "because the append is a redirect". But only agents
write action scripts today: no core script writes under `ACTIONS_DIR` (`grep ACTIONS_DIR lib bin`).
**Context:**
- CORE-RULES "Copy-ready steps" sends `&&`, `;`, `|` and second lines to a script. A single `>>` isn't in that list.
- `steps_lint` passes a one-line block that holds a redirect (`lib/steps.sh:59-69`).
- The ship skill's step 1 is done by the lead, who may write an action script.
**Options:**
  A. init prints one numbered step per repo, each a single append to that repo's `.git/info/exclude`. In the ship
     skill, the lead writes an action script when more than one repo needs it.
  B. init writes `<ACTIONS_DIR>/<NN>-exclude-specs.sh` and prints `bash <path>`. That is a new file-writing behaviour
     for a core script.
  C. Defer: the plan uses A.
**Recommendation:** A, because it adds no new behaviour and passes `steps_lint`. Confidence: medium.
  What would change it: the user reading a redirect as more than one command.
  If it turns out wrong: about 20 lines in `lib/hawthorne/run.sh`.
**Timeline impact:** none for A; B adds about 10 min to T7.

**Settled by the spec, the code or the Delegation (noted so nobody asks again):**
- *Folded ids (core-config-trust D-1 A, the precedent).* tasks.md's test-only T1, T4, T6 and T8 are the test-writer
  steps of T2, T5, T7 and T9, with the same files. Each id gets a `test(Tn)` commit, then a `feat(Tn)`. T3 is
  test-only, and T10 has no tests. The Task index lists T2, T3, T5, T7, T9 and T10.
- *Mock values (R21's scratch-copy clause applies twice).*
  - `AGENT_ISOLATION=caller` in the workspace mock would fail the locked `tests/test-pipeline-agents.sh:172-174`, which
    wants `isolation: worktree` in the `ws` test-writer and implementer renders.
  - `HANDOFF_TEMPLATE` in the web mock would fail `tests/test-pipeline-ship.sh:275-284`, which wants the web render's
    `git push` step.
  - So the mocks only add:
    - the workspace mock: `AGENT_ISOLATION=worktree` (the default, written out, as `AUDIT_VALUES=off` was), and a
      `kit_isolation` in `kit/adapter.sh`;
    - the web mock: `SPECS_TRACKED=yes` (written out), and `kit/handoff.txt`, with the key left unset.
  - Tests append `caller`, `none`, `SPECS_TRACKED=no` and `HANDOFF_TEMPLATE=@KIT@/kit/handoff.txt` in scratch copies
    (the last line wins for an `s` key).
  - The path is `@KIT@/kit/handoff.txt`, as `MORNING_ACTIONS_TEMPLATE` is in the mocks, not design §4's
    `@KIT@/handoff.txt`. `@KIT@` is the directory that holds `kit/`.
- *The mock's `kit_isolation`:*
  - it prints `none` when `<root>/.demo/in-place` exists, and `worktree` otherwise, with exit 0;
  - it appends one line a call to `$MOCK_CALL_LOG` when that's set, as the file's other functions do;
  - it is `shellcheck` clean (`tests/run.sh` checks `tests/mocks/*/kit/*.sh`).
- *Health probes `kit_isolation` only under `caller`* (R6's last line: nothing else calls it). So both mocks' health
  output is unchanged at the defaults. The probe runs once, on the kit root (`kc_main` of the root). Design §1's
  `health_adapter_fns` doesn't exist: health is `cmd_health`, `bin/kit-info:338-463`.
- *R13 is a test only.* init has no `git ls-files` check. It reads the spec through `hw_kit` → `kit-status --json`
  → `spec_cat`, which reads the copy on disk at a workspace root (`lib/status/store.sh:98-121`). `hw_spec_cat` does the
  same (`lib/hawthorne/run.sh:140-146`).
- *R12 runs in preflight too.* The clean-tree check is preflight's (`lib/hawthorne/run.sh:172-173`), and init
  refuses until preflight has passed (`:307-308`). With the check only in init, the user would first get preflight's
  "working tree isn't clean: docs/specs/…". So under `SPECS_TRACKED=no`:
  - preflight prints a FAIL line naming the exclude step, before its clean-tree line;
  - init stops with the numbered step, as R12 says.
- *`kc_specs_ignored`* goes in `lib/common.sh`, which holds the other `kc_` helpers and which `bin/kit-info`,
  `bin/kit-status` and `bin/hawthorne` all source. `kit-info specs-ignored` checks whatever the key's value is; the
  skill calls it only under `SPECS_UNTRACKED`.
- *The renderer move keeps `lib/steps.sh`'s contract.* The locked `tests/test-steps.sh:245-276` sources it and wants no
  variable but `STEPS_N` and `STEPS_HEADER_ERE`. Calling its functions may leave nothing but `STEPS_N`. So:
  - `steps_from_template` uses locals only. `HW_BUF`, `HW_OPEN` and `HW_PROSE` go, with `hw_flush_buf`, and the
    flush becomes a nested step;
  - it reports a missing template by its return code, with no output, and `report.sh` sets `HW_TPL_MISSING` from that;
  - it uses printf, not `say`, and bash, coreutils and awk only (`lib/steps.sh:3-5`). Callers strip ANSI sequences
    from the title first (`hw_clean` in `report.sh`), and `steps_from_template` does the `tr -d` that
    `hw_actions_for` does today;
  - its signature is design §3's: `<template> <slug> <title> <ship> <base> <evidence or -> <repo> <review-unit>`.
- *`kit-status handoff` readings:*
  - the evidence path is absolute when the file exists, and `-` otherwise, so the `{{?EVIDENCE}}` lines drop;
  - `{{REPO}}` is `.` in a single repo. In a workspace, each group is a `### <repo>` line, then a "Go to <repo>" `cd`
    step, then the template's steps, then a last "Go back to the workspace root" step. That is
    `hw_section_actions`' shape (`lib/hawthorne/report.sh:160-172`), without its no-remote substitution;
  - it exits 1, naming the branch, when no repo has the ship branch. R16 gives exit 1 for an unknown slug, and here
    there is equally nothing to hand off;
  - the verb shadows a spec named `handoff` (`bin/kit-status:72` sends any other word to `cmd_detail`), as `init` and
    `campaign` already do.
- *The ship skill with `HANDOFF_TEMPLATE` set (R18):*
  - steps 1-2 (push, open the review unit) and line 57's "repeat the push" become `{{!HANDOFF_TEMPLATE}}`;
  - a `{{?HANDOFF_TEMPLATE}}` line says to run `kit-status handoff <slug>` and give its steps as printed;
  - the report, cleanup and deploy steps stay, numbered on from the last step it printed. The rendered step list must
    still pass `steps_lint`.
- *`hawthorne task … done --branch <ship>` already works in place:* a branch is its own ancestor
  (`lib/hawthorne/run.sh:430-436`). The in-place text passes the ship branch.
- *A bad `AGENT_ISOLATION` value sets none of the three derived names.* That follows R22 literally, and health FAILs
  it (R8).
- *Production actions:* none. Nothing is deployed, migrated or published, and no hosted database is involved.

## Needs attention

1. **Brief 1 must be answered, and the edit committed on main, before `/hawthorne prep`.** Without it the night parks
   at T5. prep's preflight fingerprint should be taken after that commit.
2. **M2's target is 2026-11-28 ("S4, Saturday day"), but this run starts tonight and ends on 2026-11-29.**
   `kit-status` will show M2 late. The dates are the user's (requirements.md); moving them is a user edit.
3. **Design references, checked on main at `47e2c77`:**
   - `is_derived` and `render_value` are `bin/kit-info:501-519`, not `:453-471`;
   - `hw_actions_for` is `lib/hawthorne/report.sh:91-126`. `HW_BUF` is `:84` and `hw_flush_buf` `:86-90`, not
     `:86-126`;
   - `health_adapter_fns` doesn't exist (see Settled);
   - `kit-info`'s own `--help` range is also hard-coded in `bin/kit-info` (`sed -n '3,25p'`, in the dispatch), and
     `kit-status`'s in `bin/kit-status:47` (`'2,33p'`). Each changes with the header and with AGENTS.md:30-31
     (R23);
   - the rest hold: `store.sh:112`, `run.sh:129-146`, `kit-guard-tests.sh:69-75`, `skills/ship/SKILL.md:11-15` and
     `:64-118`, and `agents/*.md:5`.
4. **The word rules for sources apply to every added template line.** The locked `tests/test-pipeline-ship.sh:420-435`
   and `tests/test-pipeline-agents.sh` refuse three things in a source:
   - literal `docs/specs`, `docs/proposals` and `.kit/`: write `{{SPECS_DIR}}` and `{{PROPOSALS_DIR}}`;
   - bare `/ship`-style commands: write `/{{SKILL_SHIP}}`;
   - tool names (`docker`, `semgrep`, …).
   T5, T7 and T9 write only `{{…}}` forms.
5. **The 0.4.0 render reference is a fixture,** `tests/fixtures/render-0.4.0.sha256`. T5's test-writer renders it
   from the sources as they are when T5 starts. T2 and T3 don't touch agents or skills, so that is 0.4.0's text.
   - It holds 5 agents and 9 skills on both mocks: 28 sums, taken after `$CORE` and `$WORK` are replaced by fixed
     words, because renders hold absolute paths.
   - A later spec that changes a source must update the fixture in the same commit.
   - Fixtures aren't in `PROTECTED_TESTS`, so the guard doesn't stop an implementer editing one. No implementer owns
     `render-0.4.0.sha256` or T9's morning reference, and the reviewer checks `git log` on both.
6. **R7's probe feeds synthetic payloads.** That Claude Code sends `agent_type` for a subagent spawned without
   `isolation:` is a guess. It is the field the hook keys on (`hooks/kit-guard-tests.sh:71-75`), and no test can see
   what Claude Code sends. The in-place flow in a real run is skill text, and nothing exercises it tonight. This repo
   stays on `worktree`.
7. **Two `agent-verify` runs in one checkout wipe each other's logs** (journal, S3). In a run, the lead runs `fast` in
   the main checkout and subagents run in their worktrees. Nobody starts a second one in the main checkout, and an
   empty step log there is a collision, not a test failure.
8. **e2e: no e2e task.** `kit-info slots e2e` gives the kit's Playwright slot, which is for UI and HTTP journeys. This
   spec changes command-line verbs, templates and a hook probe. Each test drives `$CORE/bin/*` end to end on scratch
   repos and workspaces.
9. **For the review, these readings are the plan's, not the spec's:**
   - R12 in preflight;
   - `handoff`'s exit 1 with no ship branch;
   - health probing `kit_isolation` only under `caller`;
   - brief 3's A.
   C-6's extra round should take R7's probe and `kit-info isolation`'s fail-to-`none` together.

## How the plan is built

- **One package.** `agent-verify paths` shows one root and no `package.json`. `fast` is `EXTRA_FAST_CMD`, which is
  `tests/run.sh`:
  - it runs every `tests/test-*.sh` in parallel (D-5 A), then shellcheck 0.11;
  - that took 241 s for 128 files on 2026-11-26. There are 171 now, so allow about 5-6 min.
- **Verify lines.** Each task's verify is its own test files, then `agent-verify fast`. That `fast` is the hawthorne
  skill's step-5 `fast`: run it once, not twice. No task runs `full`. The lead runs `agent-verify full` on the stage
  branch after T10, in the background, while the reviewer reads.
- **Tests first, inside each id (D-1 A).**
  - The test-writer writes only the files under *tests*, and commits them as `test(Tn): …`.
  - The implementer writes only the files under *code*, and commits them as `feat(Tn): …`.
  - A wrong test goes back to the test-writer, as a new file: once committed, a test is locked.
- **Order: T2, T3, T5, T7, T9, T10, all serial.** T5, T7 and T9 share four files: `skills/ship/SKILL.md`, the
  agents, `bin/kit-info` and AGENTS.md:30-31. T3 shares nothing, and its probe answers early whether a hook change is
  needed. Hawthorne runs one foreground task at a time, in index order. No two tasks that could run together own the
  same file.
- **Frozen here:**
  - every existing `tests/test-*.sh`, plus `tests/lib.sh`, `tests/run.sh` and `tests/stub-claude.sh`;
  - every existing mock line;
  - `hooks/` (unless T3's probe fails, below), `lib/kit-rules.sh`, `lib/kit-common.sh`, `lib/hawthorne/policy.sh`,
    `lib/hawthorne/session.sh` and `lib/hawthorne/overlay.sh`;
  - `lib/install/`, `lib/moab/`, `lib/verify/`, `lib/stacks/`, `bin/agent-verify`, `tools/`, `rules/` and `templates/`.

  A task that needs anything else stops and reports it. With brief 1 A, no task needs an edit to a locked test.
- **Rules for every task:**
  - A new test file is mode 100755 (`git ls-files -s`) and `shellcheck -x -S style` clean (0.11, SC2329 and SC2154
    included) from the repo root before its first commit. It holds no run of twelve digits: write `touch -d @<epoch>`.
  - Tests source `tests/lib.sh` and call the core by path (`$CORE/bin/kit-info`, `$CORE/bin/kit-status`,
    `$CORE/bin/hawthorne`, `$CORE/hooks/…`). They use both mocks, through scratch copies under `$WORK`. Aim for under a
    minute per file.
  - Pin only what you depend on. Never pin `KA_KEYS`' length, a `--help` range, line counts or the whole health
    output. `tests/test-release-files.sh` checks the ranges.
  - A test that reads `docs/specs/` skips without `$CORE/docs/specs`, printing `# SKIP` (R24; release-0-4-0 brief 3).
  - The test-writer checks its cases against a throwaway reference in `$TMPDIR`, built with `cp -R` and the file tools,
    one plain command per call (journal: a run's gate refuses compound commands from subagents). The lead copies the
    reference patch to `.agent/tmp/` for the implementer.
  - Scratch repos' branch is never named `main` (journal: a run's guard refuses `git commit` there).
  - Capture first, then grep; never `cmd | grep -q` under `pipefail`. Never `while … done < <(cmd)` where an empty
    result would mean "allow" (AGENTS.md Traps).
  - Synthetic data only. No test, fixture or commit message names a deploy command, a real env file in a command line,
    git's hook-skipping flag or one of the user's Moab commands (CLAUDE.local.md, journal S2b). Write such fixtures
    with the file tools.
  - Commit named paths only (`git add <files>`), never `-A`.
  - A template edit keeps the defaults' render byte for byte. New text goes on `{{?NAME}}` and `{{!NAME}}` lines, and
    a sentence that differs is rewritten as two whole-line variants. Text that also holds for `caller`'s worktree tasks
    uses `{{!AGENT_IN_PLACE}}`, not `{{?AGENT_IN_WORKTREE}}`, so the `caller` render keeps the worktree flow it falls
    back to.

## Tasks

### T2: The interface: three keys, a function, derived names, docs, fixtures, mock additions, release notes (tasks.md T1 + T2)
- verify: `bash tests/test-kit-info-pipeline-places.sh && agent-verify fast`
- goal: register `AGENT_ISOLATION`, `SPECS_TRACKED` and `HANDOFF_TEMPLATE` (with `kit_isolation`) at 0.4.0's
  behaviour, teach `kit-info render` the four derived names, and document all of it
- requirements: R1, R9, R15, R20, R21, R22, R24, R25
- size: M (about 190 lines: a test of about 90; 3 `KA_KEYS` rows and a `KA_FUNCTIONS` line; about 12 lines in
  `bin/kit-info`; about 40 ADAPTER.md lines; 4 MIGRATION.md lines; 6 fixture lines; about 25 mock lines; about 10
  release-note lines)
- milestones: M2
- owns:
  - tests (test-writer): `tests/test-kit-info-pipeline-places.sh` (new). The cases:
    - with no adapter, `kit-info get` and `--json` give `worktree`, `yes` and an empty `HANDOFF_TEMPLATE`. `kit-info`
      lists `kit_isolation()` as not defined;
    - the workspace mock reads back `AGENT_ISOLATION=worktree` from `adapter`, and lists `kit_isolation()` as
      defined. The web mock reads back `SPECS_TRACKED=yes` from `adapter`, with `HANDOFF_TEMPLATE` empty;
    - `tests/mocks/web/kit/handoff.txt` exists, with two `step:` lines and a `note:` line. A scratch copy with
      `HANDOFF_TEMPLATE=@KIT@/kit/handoff.txt` reads back the absolute path;
    - the workspace mock's `kit_isolation`, called through `ka_call` on scratch roots, prints `none` with
      `.demo/in-place` and `worktree` without it, both with exit 0, and logs to `$MOCK_CALL_LOG`;
    - MIGRATION.md:
      - `## New adapter keys` has the three rows with `(0.5.0)`, and the defaults `worktree`, `yes` and `(none)`;
      - `## New adapter.sh functions` names `kit_isolation` with `(0.5.0)`;
    - ADAPTER.md:
      - "Pipeline templates" names `AGENT_ISOLATION` and `SPECS_TRACKED`, and "Reviews" names `HANDOFF_TEMPLATE`;
      - the adapter.sh section names `kit_isolation` and its exits (0, 3, anything else);
      - it names `kit-info isolation`, `kit-info specs-ignored`, `kit-status handoff` and the four derived names;
    - `kit-info render` on scratch templates:
      - for each of `worktree`, `none` and `caller`, exactly the right one of `{{?AGENT_IN_WORKTREE}}`,
        `{{?AGENT_IN_PLACE}}` and `{{?AGENT_BY_PLACE}}` keeps its line, and the `{{!…}}` lines are the reverse;
      - `SPECS_UNTRACKED` is set only for `SPECS_TRACKED=no`;
      - `{{AGENT_IN_PLAC}}` still exits 2 with "unknown key";
    - the derived names aren't keys. An adapter line `AGENT_IN_PLACE=yes` is a health WARN "unknown key", and
      `kit-info` doesn't list it;
    - `docs/specs/core-pipeline-places/release-notes.md` exists, and names the three keys and the three verbs. This
      case runs only when `$CORE/docs/specs` exists, and otherwise prints `# SKIP` (R24).
  - code (implementer):
    - `lib/adapter.sh`: the three `KA_KEYS` rows with design §4's text, and `KA_FUNCTIONS+=(kit_isolation)  # 0.5.0`.
      `AGENT_ISOLATION` and `SPECS_TRACKED` go with the pipeline-template keys, and `HANDOFF_TEMPLATE` goes after
      `MORNING_ACTIONS_TEMPLATE`;
    - `bin/kit-info`: `is_derived` and `render_value` only, for the four names, from `ka_get`. Nothing else in the
      file;
    - `ADAPTER.md`: the rows, the function, the three verbs and the derived names;
    - `MIGRATION.md`: three rows and one function line, each `(0.5.0)`;
    - `tests/fixtures/kit-info-defaults.tsv` and `tests/fixtures/kit-info-full.tsv`: three lines each, at the
      `KA_KEYS` positions;
    - `tests/mocks/workspace/kit/adapter.conf`: `AGENT_ISOLATION=worktree`, appended;
    - `tests/mocks/workspace/kit/adapter.sh`: `kit_isolation`, appended. `git diff` shows only `+` lines;
    - `tests/mocks/web/kit/adapter.conf`: `SPECS_TRACKED=yes`, appended;
    - `tests/mocks/web/kit/handoff.txt` (new): a two-step template with a `note:` line, using `{{SHIP}}`, `{{BASE}}`,
      `{{TITLE}}`, `{{REVIEW_UNIT}}` and a `{{?EVIDENCE}}` line. It holds no push command, because it stands for a
      review system without one;
    - `docs/specs/core-pipeline-places/release-notes.md` (new): a CHANGELOG line for each of C-6, C-7 and C-8,
      naming the keys, the function and the verbs, marked 0.5.0.
- deps: none
- before committing, these locked suites must pass unchanged. A mock value that changes one moves to a scratch copy
  (R21):
  - `tests/test-kit-info.sh`, `test-migration.sh`, `test-pipeline-keys.sh`, `test-install-keys.sh`,
    `test-verify-keys.sh` and `test-kit-hooks-keys.sh`;
  - `test-install-mocks.sh` (both mocks health-clean), `test-install.sh`, `test-install-check.sh` and
    `test-install-settings.sh`;
  - `test-pipeline.sh`, `test-pipeline-render.sh`, `test-pipeline-agents.sh` and `test-pipeline-ship.sh` (renders
    through the changed `render_value`);
  - `test-steps-docs.sh`, `test-slots-kit-info.sh`, `test-kit-info-config-trust.sh`, `test-kit-info-stamp-trust.sh`,
    `test-kit-info-stamp-dir.sh` and `test-kit-info-verify-kit.sh`;
  - `test-config-trusted.sh`, `test-config-trusted-review-r1.sh`, `test-config-trusted-hooks.sh`,
    `test-kit-guard-tests-repo-globs.sh` and `test-kit-guard-tests-repo-globs-order.sh` (these read the workspace
    mock's `adapter.sh`);
  - `test-verify-kit-modes.sh`, `test-release-files.sh` and `test-clean.sh`.
- risk: medium. It's the shared interface (`lib/adapter.sh` is a risk path), and the mocks feed about 100 locked
  tests. A mock addition that changes one of them is caught here.

### T3: The HEAD-lock probe in the main checkout (tasks.md T3)
- verify: `bash tests/test-kit-guard-tests-inplace.sh && agent-verify fast`
- goal: prove that an implementer in the main checkout is refused an edit of a test committed at HEAD, exactly as in
  a worktree, with the protected-test and base-branch rules unchanged
- requirements: R7, R25
- size: M (a test of about 130 lines; no code expected)
- milestones: M2
- owns:
  - tests (test-writer): `tests/test-kit-guard-tests-inplace.sh` (new). On scratch copies of both mocks (on the
    workspace mock, a scratch workspace with a repo under it), design §1's cases, fed to `$CORE/hooks/kit-guard-tests.sh`
    as Edit payloads:
    - a base with `tests/old.test.js`, and a branch `<prefix>x` whose commit adds `tests/new.test.js`. Never a branch
      named `main`;
    - with `cwd` the main checkout and no worktree anywhere:
      - an Edit of `tests/new.test.js` with `agent_type` the rendered implementer name: exit 2, "committed by the
        test-writer";
      - the same Edit with no `agent_type`: allowed;
      - an Edit of `tests/old.test.js` by either: exit 2;
      - a new, uncommitted `tests/third.test.js` by the implementer: allowed;
    - the same four cases from a `git worktree add` copy give the same exits and the same stderr wording;
    - `.agent/allow-test-edits` in the main checkout allows them in both places, as today.
  - code: none expected. If a case differs from the worktree answer, the implementer may change only
    `hooks/kit-guard-tests.sh`, and only to tighten (Delegation, "May decide"), with that test unchanged. Anything else
    parks with a brief.
- deps: none
- before committing (and, if the hook changes, unchanged after): `tests/test-kit-guard-tests.sh`,
  `test-kit-guard-tests-repo-globs.sh`, `test-kit-guard-tests-repo-globs-order.sh`, `test-kit-fail-closed.sh`,
  `test-kit-hooks-health.sh`, `test-config-trusted-hooks.sh`, `test-config-trusted-hooks-scope.sh` and
  `test-contract.sh`.
- risk: high if the hook changes (a guard, and AGENTS.md's extra review round), low otherwise. Design §1 reads the hook
  as already right: `git -C <root> cat-file -e HEAD:<rel>` uses the checkout's own HEAD, which in place is the ship
  branch.

### T5: In-place agents: the isolation key in the templates, `kit-info isolation`, health (tasks.md T4 + T5)
- verify: `bash tests/test-pipeline-isolation.sh && bash tests/test-kit-guard-tests-inplace.sh && agent-verify fast`
- goal: `worktree` renders as 0.4.0, `none` and `caller` drop the `isolation:` line and give the in-place and
  per-place flows, and `kit-info isolation` answers `worktree` or `none` from `kit_isolation`, failing to `none`
- requirements: R1, R2, R3, R4, R5, R6, R8, R23, R25, R26. Brief 1 (A) and brief 2 (A)
- size: L (about 260 lines: a test of about 150 and a 28-line fixture; about 45 lines in `bin/kit-info`; about 30
  template lines). It's kept whole because the verb, its health lines and the `caller` text that runs it are one
  contract. The code alone is M.
- milestones: M2
- owns:
  - tests (test-writer):
    - `tests/fixtures/render-0.4.0.sha256` (new): see Needs attention 5. It is rendered before any template changes,
      on scratch copies at the defaults (the web one with `HANDOFF_TEMPLATE` unset).
    - `tests/test-pipeline-isolation.sh` (new). The cases:
      - R2: on both mocks at the defaults, every `agents/*.md` and `skills/*/SKILL.md` render matches the fixture.
        The test-writer and implementer keep `isolation: worktree`;
      - R3, on scratch copies with `none` and with `caller`:
        - the test-writer and implementer have no `isolation:` line, and the other three agents render as at the
          default;
        - `kit-info render` exits 0 on every source, and no render holds `{{`;
      - R4 (`none`):
        - the ship and hawthorne renders run tasks one at a time, in the main checkout, on the rendered
          `<BRANCH_PREFIX><slug>`;
        - the test-writer's `test(<id>)` commit comes before the implementer;
        - they hold no "at most 5 in flight", no scratch worktree, and no "Clean up merged worktrees" step;
        - the step list still passes `steps_lint`;
      - R5 (`caller`): both renders name `kit-info isolation` before each spawn, `isolation: worktree` on a
        `worktree` answer, and the in-place form on `none`. They keep the worktree fan-out and the cleanup step;
      - R6:
        - `worktree` and `none` print themselves, and `$MOCK_CALL_LOG` stays empty (never called);
        - `caller` with no function prints `worktree` and exits 0;
        - `caller` with scratch `kit_isolation`s:
          - exit 0 with `none` gives `none`, and exit 0 with `worktree` gives `worktree`;
          - exit 3 gives `worktree`;
          - exit 1, exit 0 with `maybe`, exit 0 with two lines, and a killed bash each give `none`, with a stderr
            warning that names the exit;
        - `<root>` is the git toplevel of `<dir>`, or `<dir>` itself outside a repo, and `<dir>` defaults to the
          current directory;
        - on the workspace mock with `caller`, a repo with `.demo/in-place` gives `none` and another gives
          `worktree`;
      - R8: health FAILs for `AGENT_ISOLATION=bogus`, for `caller` with no function, and for `caller` with a
        crashing function. It has no FAIL for `caller` with the mock function, or for both mocks as committed;
      - brief 1's reverse half: `AGENT_IN_WORKTREE`, `AGENT_IN_PLACE` and `AGENT_BY_PLACE` are each named by at
        least one source;
      - `kit-info --help` lists `isolation` (no range pinned).
  - code (implementer):
    - `agents/test-writer.md` and `agents/implementer.md`: line 5 becomes
      `{{?AGENT_IN_WORKTREE}}isolation: worktree`. The few body lines that are false in place get two-line variants:
      the implementer's description ("in an isolated worktree") and the test-writer's "Commit on your worktree
      branch";
    - `skills/ship/SKILL.md`: steps 4-6, the mutations sentence, "Step 5 — Clean up merged worktrees" and "## Cleaning
      up", as design §1 says;
    - `skills/hawthorne/SKILL.md`: the task loop's worktree lines (`:109-124`) and the foreground note (`:79-84`);
    - `bin/kit-info`:
      - the `isolation` verb;
      - its header line, and the `--help` range in the dispatch;
      - health's `AGENT_ISOLATION` value check, and the `caller` probe;
    - `AGENTS.md`: the `kit-info` range on line 30-31, in the same commit (R23).
- deps: T2, T3
- before committing:
  - every `tests/test-pipeline-*.sh` (`test-pipeline.sh`, `-agents`, `-keys`, `-render`, `-review`, `-rules`,
    `-ship`, `-skills`), `test-slot-templates.sh` and `test-steps-docs.sh`;
  - every `tests/test-install-*.sh` and `test-install.sh` (they install the rendered files);
  - `test-kit-info.sh`, `test-kit-hooks-health.sh`, `test-release-files.sh` (the `--help` ranges),
    `test-hawthorne-preflight-stamp.sh` (the hawthorne skill's prep text) and `test-contract.sh`;
  - T2's `test-kit-info-pipeline-places.sh`.
- risk: high. It changes what every kit's lead tells its agents. The fail-to-`none` path is what keeps the HEAD lock
  when the kit's function breaks. It gets C-6's extra review round.

### T7: Personal specs: the untracked text, `kit-info specs-ignored`, init and preflight (tasks.md T6 + T7)
- verify: `bash tests/test-pipeline-specs-untracked.sh && bash tests/test-hawthorne-specs-untracked.sh && agent-verify fast`
- goal: under `SPECS_TRACKED=no`, the skills never commit the spec, agents get its absolute path, and /ship, preflight
  and init stop with the exclude step when git can see the specs. Under `yes`, everything is as 0.4.0
- requirements: R9, R10, R11, R12, R13, R14, R23, R25, R26. D-1 A; brief 3 (A)
- size: L (about 280 lines: two tests of about 180; about 15 lines in `lib/common.sh`; about 30 in `bin/kit-info`;
  about 25 in `lib/hawthorne/run.sh`; about 30 template lines). It's kept whole because the skill's step 1 runs the
  verb, and init gives the same step. The code alone is M.
- milestones: M2
- owns:
  - tests (test-writer):
    - `tests/test-pipeline-specs-untracked.sh` (new). The cases:
      - R10: with `SPECS_TRACKED=yes`, both mocks' renders match T5's fixture;
      - R11, `no`, on scratch copies:
        - ship's step 1 asks that the spec exists and is approved under the main checkout's rendered `SPECS_DIR`. It
          still asks that the kit config is committed and the tree is clean in each repo, and it doesn't say the spec
          is "committed on the base branch";
        - it has no `docs(<slug>): plan` commit, and no `decisions.md` commit in steps 3 or 10;
        - it names `kit-info specs-ignored`;
        - every agent render names the spec by its absolute path in the main checkout, and says never to commit
          under it;
        - the hawthorne skill has no "commit `plan.md`" and no "Commit the answered `decisions.md`";
        - no render holds `{{`;
      - brief 1's reverse half: `SPECS_UNTRACKED` is named by at least one source;
      - R12, `kit-info specs-ignored`:
        - exit 0 when `SPECS_DIR/` is in the repo's `.git/info/exclude`;
        - exit 1 when it isn't, printing the repo;
        - exit 0 when `SPECS_DIR` is outside the repo;
        - exit 0 at a workspace root that isn't a git repo;
        - in a workspace with one repo holding the specs dir, exit 1 naming only that repo;
      - R14: health FAILs for `SPECS_TRACKED=maybe`, and has no FAIL for `yes` or `no`.
    - `tests/test-hawthorne-specs-untracked.sh` (new), using `tests/stub-claude.sh` as `tests/test-contract.sh` does.
      The cases:
      - R13: on a scratch workspace mock (its root isn't a repo), the spec and plan are only on disk. Preflight and
        init find the spec under `SPECS_TRACKED=yes` and under `no`;
      - R12, on a single-repo scratch (web mock) with `no` and the specs not ignored:
        - preflight FAILs naming the exclude step;
        - with the exclude line added, preflight passes. Then, with the line removed, init stops with exit 2 and
          a numbered step that `steps_lint` passes, whose block appends `<SPECS_DIR>/` to that repo's
          `.git/info/exclude`;
        - running that block makes init go on;
      - under `yes`, preflight's and init's output is unchanged by an unignored specs dir.
  - code (implementer):
    - every `agents/*.md`: the spec-path line's `{{?SPECS_UNTRACKED}}` variant (design §2);
    - `skills/ship/SKILL.md`: steps 1, 3 and 10, and the spawn briefs' spec path;
    - `skills/hawthorne/SKILL.md`: prep steps 1-2, and task step 6's `decisions.md` commit;
    - `lib/common.sh`: `kc_specs_ignored <repo>`;
    - `lib/hawthorne/run.sh`: the check in `cmd_preflight` and `cmd_init`, under `SPECS_TRACKED=no` only;
    - `bin/kit-info`:
      - the `specs-ignored` verb;
      - its header line, and the `--help` range in the dispatch;
      - health's `SPECS_TRACKED` value check;
    - `AGENTS.md`: the `kit-info` range, in the same commit (R23).
- deps: T5
- before committing:
  - every `tests/test-pipeline-*.sh`, every `tests/test-install-*.sh`, `test-install.sh`, `test-slot-templates.sh`
    and `test-steps-docs.sh`;
  - `test-contract.sh`, `test-moab.sh` (slow: it runs real Hawthorne nights on both mocks, so start it first),
    `test-hawthorne-preflight-stamp.sh`, `test-hawthorne-settings-files.sh`, `test-hawthorne-settings-files-edges.sh`,
    `test-hawthorne-settings-non-object.sh` and `test-hawthorne-session-env.sh`;
  - `test-kit-info.sh`, `test-kit-common.sh`, `test-config-trusted.sh` (both source `lib/common.sh`) and
    `test-release-files.sh`;
  - T2's and T5's new tests.
- risk: medium-high. preflight and init gate every run, and `lib/common.sh` is sourced by every hook. The check must
  change nothing under `yes`.

### T9: Hand-off steps from a template: the shared renderer and `kit-status handoff` (tasks.md T8 + T9)
- verify: `bash tests/test-status-handoff.sh && bash tests/test-pipeline-ship-handoff.sh && agent-verify fast`
- goal: the morning renderer moves into `lib/steps.sh` unchanged in output, and `kit-status handoff <slug>` prints a
  kit's hand-off steps through it, per repo in a workspace. The ship skill uses it when the key is set
- requirements: R15, R16, R17, R18, R19, R23, R25, R26
- size: L (about 300 lines: two tests of about 180 and a reference file; about 50 lines moved into `lib/steps.sh`;
  about 70 in `lib/status/handoff.sh`; about 10 in `bin/kit-status`; 1 in `bin/kit-info`; about 20 template lines).
  It's kept whole because the move and the new caller must land together, or the morning report and the verb
  diverge. The code alone is about 150 lines.
- milestones: M2
- owns:
  - tests (test-writer):
    - `tests/fixtures/morning-actions-0.4.0.txt` (new): `hw_section_actions`' output for a scratch run on both mocks
      (one spec with evidence, one without), rendered from the code as it is when T9 starts, with paths normalized.
    - `tests/test-status-handoff.sh` (new). The cases:
      - on a web-mock scratch with `HANDOFF_TEMPLATE` set and a ship branch: steps numbered from 1, with `{{SHIP}}`,
        `{{BASE}}`, `{{SLUG}}`, `{{TITLE}}` (quotes and `$` stripped), `{{REVIEW_UNIT}}` and `{{REPO}}` (`.`) filled;
      - the `note:` line as prose, and a step with no command as "Do this by hand.";
      - `{{?EVIDENCE}}` and `{{!EVIDENCE}}` with and without an evidence file, and `{{EVIDENCE_Q}}` quoted;
      - on a workspace scratch with the branch in two of three repos:
        - two groups, each headed by its repo, numbered across both;
        - no group for the third repo, and each repo's own base in `{{BASE}}`;
      - exit 2, naming `HANDOFF_TEMPLATE`, when the key is empty, and again when the file is missing;
      - exit 1 for an unknown slug, and for a slug with no ship branch anywhere (Settled);
      - it runs the same from a linked worktree, and writes nothing (`.agent/status/` unchanged);
      - R17: every output passes `steps_lint --generated` and ends with `steps_end`'s `---`;
      - R19: the template's text is never run. A template line `touch $WORK/ran` leaves no file;
      - R17: the morning report section, from the code after the move, equals `morning-actions-0.4.0.txt` on both
        mocks;
      - R19: health FAILs when `HANDOFF_TEMPLATE` names a missing file, and has no FAIL when it's empty or exists.
    - `tests/test-pipeline-ship-handoff.sh` (new). The cases:
      - R18, empty: both mocks' ship renders match T5's fixture;
      - R18, set (a web scratch copy):
        - the hand-off names `kit-status handoff <slug>`, with no `git push` block and no "Open the" step;
        - the report, cleanup and deploy steps remain, and the rendered step list passes `steps_lint`;
        - in a workspace scratch copy, there's no "repeat the push";
      - brief 1's reverse half: `HANDOFF_TEMPLATE` is named by the ship source.
  - code (implementer):
    - `lib/steps.sh`: `steps_from_template`, and one header line documenting it (Settled: locals only, a return code
      for a missing file, bash, coreutils and awk);
    - `lib/hawthorne/report.sh`: `hw_actions_for` calls it with `MORNING_ACTIONS_TEMPLATE` and `REVIEW_UNIT`.
      `HW_BUF` and `hw_flush_buf` go;
    - `lib/status/handoff.sh` (new): `cmd_handoff`;
    - `bin/kit-status`: source `handoff.sh` and `lib/steps.sh`; the `handoff` verb; its header line; and the
      `--help` range at `:47`;
    - `bin/kit-info`: one health line in `cmd_health`, next to `MORNING_ACTIONS_TEMPLATE`'s (R19);
    - `skills/ship/SKILL.md`: step 10 and "## Hand-off steps" (Settled);
    - `AGENTS.md`: the `kit-status` range, in the same commit (R23).
- deps: T7
- before committing:
  - `tests/test-steps.sh` (the namespace check, `:245-276`), `test-steps-report.sh`, `test-steps-report-edges.sh`,
    `test-steps-docs.sh`, `test-hawthorne-report-redaction.sh` and `test-redaction-edges.sh`;
  - every `tests/test-status-*.sh` (the verb list: `decision-answer-stderr`, `decision-by-hand`,
    `decision-large-log`, `decision-unblocked` and `report-adjacent-ids`), `test-contract.sh` and `test-moab.sh`
    (the morning report in a campaign);
  - every `tests/test-pipeline-*.sh`, every `tests/test-install-*.sh` and `test-install.sh`;
  - `test-kit-info.sh`, `test-install-mocks.sh` and `test-release-files.sh`;
  - T2's, T5's and T7's new tests.
- risk: medium-high. The morning report is what the user acts on each morning (R17), and `lib/steps.sh` is shared. The
  verb only reads.

### T10: The release notes' last lines, and a final read of the renders (tasks.md T10)
- verify: `bash tests/test-kit-info-pipeline-places.sh && bash tests/test-pipeline-isolation.sh && bash tests/test-pipeline-specs-untracked.sh && bash tests/test-pipeline-ship-handoff.sh && agent-verify fast`
- goal: the CHANGELOG lines for C-6, C-7 and C-8 are final. Every rendered file on both mocks has been read against
  R2, R10 and R18, and the reading is recorded in the hand-off
- requirements: R24, and R2, R10 and R18 (the read)
- size: S (about 20 lines)
- milestones: M2
- owns:
  - tests: none. T2's test checks the file.
  - code (implementer): `docs/specs/core-pipeline-places/release-notes.md` (the last lines). The read covers each
    render under `none`, `caller`, `SPECS_TRACKED=no` and `HANDOFF_TEMPLATE` set, on scratch copies, looking for text
    that is false in that mode. Each finding goes back to T5, T7 or T9's owner as a new task for the wrap-up, never
    as an edit here.
- deps: T9
- before committing: every test named in its verify line.
- risk: low.

### T11: Round 2's fixes: the component walk, a literal check-ignore, the in-place HEAD check (tasks.md T11; S5)
- verify: `bash tests/test-pipeline-places-review-s4-r2.sh && agent-verify fast`
- goal: under `SPECS_TRACKED=no`, `kit-info specs-ignored` exits 0 only when git ignores every file under SPECS_DIR,
  for every path round 2 found (links inside the repo, `link/../specs`, an absolute SPECS_DIR through a linked path to
  the repo, a `.gitignore` inside, a name starting with `:`). The in-place HEAD check allows a task whose tests are
  already committed, and a resumed task. Under `SPECS_TRACKED=yes` nothing changes
- requirements: R25, R26, R27, R28, R29, R30, R31. D-10 A
- size: M (about 200 lines: a test of about 140; about 45 lines in `lib/common.sh`; about 15 across `bin/kit-info` and
  `lib/hawthorne/run.sh`; about 8 skill lines; about 4 ADAPTER.md lines; about 12 release-note lines)
- milestones: M2 (its 2026-11-28 target has passed, so `kit-status` shows it late; the dates are the user's)
- when: added at S4's check-in (D-10 A), after this plan was written. It runs first in S5, alone in this spec
  (`--only core-pipeline-places=T11`), on `ship/core-0-4-0-s5-core-pipeline-places`. This spec's wrap-up after it is
  its one guard review round, with the Codex second opinion (D-10 A: "with a new test file and one guard review").
  Under campaign D-13 A, only a finding that fails open against main gets a fix; anything else is a 0.5.0 known limit.
  core-status-people's branch is cut from this one afterwards (core-status-people plan.md, Settled).
- owns:
  - tests (test-writer): `tests/test-pipeline-places-review-s4-r2.sh` (new). It copies round 2's cases from the main
    checkout's `.agent/tmp/review-s4-r2/` (untracked: `repro-specs-links.sh`, `repro-gitignore-inside.sh`,
    `repro-specs-edges.sh`, `render-c.sh`, `check-fixes.sh`) and never calls them. On scratch repos under `$WORK`
    (branch `trunk`, `GIT_CEILING_DIRECTORIES=$WORK`, `WORK` in its `pwd -P` spelling), each with a scratch web-mock
    copy plus `SPECS_TRACKED=no`. "Follow the step" means: append every line `specs-ignored` printed for that repo to
    its `.git/info/exclude`, then ask again. The cases:
    - R27, D: `docs/specs` is a link to `../private/specs`. It exits 1, printing `/docs/specs` and `/private/specs/`.
      After the step: exit 0, and `git status --porcelain --untracked-files=all` is empty;
    - R27, E: `SPECS_DIR=docs/specs`, and `docs` is a link to `real`. It prints `/docs` and `/real/specs/`, and after
      the step git sees nothing;
    - R27, F: `SPECS_DIR=link/../specs`, and `link` is a link to `a/b` (the kernel's path is `a/specs`). It prints
      `/link` and `/a/specs/`, and after the step git sees nothing;
    - R27, G: an absolute SPECS_DIR through `$WORK/alias` (a link to the repo), with `docs/specs` a link out of the
      repo. It exits 1 (today: 0, "outside"), printing `/docs/specs`, and after the step git sees nothing. G2, the
      control: the same with a relative SPECS_DIR, which already works;
    - R28, I1 and I2: `docs/specs/.gitignore` holds `*` then `!*.md`, and then `/*` then `!/demo/`, with no exclude
      line. It exits 1 (today: 0). After the step: exit 0, and git sees nothing under `docs/specs/`;
    - R28, the other side: with `/docs/specs/` excluded and the directory present, it exits 0 (`check-fixes.sh` 2a).
      With SPECS_DIR not created yet, the step's line still ends in `/`;
    - R29, P: `SPECS_DIR=:specs`, with `specs/` already excluded. It exits 1 (today: 0), printing `/:specs/`, and after
      the step git sees nothing;
    - R31, finding 5 stays fail-closed: B2 (`docs/sp[e]cs`, with `docs/specs/` excluded) and S (SPECS_DIR inside a
      submodule) exit 1 before and after the step. That's the limit `release-notes.md` names;
    - controls, unchanged from S4's merge: the linked worktree (W), a `.git` file pointing nowhere (X, non-zero),
      `./my specs//` (T, works after the step) and `.` (R, exit 1);
    - R27's "every line" in hawthorne, on case D's layout in a single-repo scratch, with `tests/stub-claude.sh` as
      `tests/test-hawthorne-specs-untracked.sh` uses it:
      - preflight's FAIL line names both lines and the repo's exclude file;
      - init exits 2 with one numbered step for the repo. Its block is a single line that appends both lines to that
        exclude file, and the step list passes `steps_lint`. Running the block makes init go on;
    - R30, on both mocks, for the `none` and `caller` renders of `skills/ship/SKILL.md` and
      `skills/hawthorne/SKILL.md`:
      - the in-place check is one sentence, split at ". " as the locked `tests/test-pipeline-places-review-r1.sh`
        case 8 splits it (`:445-454`). It names `git status --porcelain`, empty, HEAD, `test(<task>)` (`test(<id>)` in
        ship) and the rendered implementer;
      - it asks for the `test(<…>)` commit only when the test-writer has just run. It names the task whose tests the
        plan says are already committed, and the resumed task, and asks that their tests be committed at HEAD
        (`render-c.sh`);
    - R31: with `SPECS_TRACKED=yes`, every default render on both mocks still matches
      `tests/fixtures/render-0.4.0.sha256`, and preflight's and init's output on case D's layout names no exclude file;
    - the release notes: `docs/specs/core-pipeline-places/release-notes.md` names R27-R30's fixes, and its Known
      limits names finding 5 (a glob character, and a SPECS_DIR inside a submodule). This case runs only when
      `$CORE/docs/specs` exists, and otherwise prints `# SKIP` (R24).
  - code (implementer):
    - `lib/common.sh`: `kc_specs_exclude` and `kc_specs_ignored` only (`:154-193`). The walk (R27), as the reviewer
      suggested:
      - start at the physical `main` for a relative SPECS_DIR, and at `/` for an absolute one;
      - take each component in turn. `.` is skipped, and `..` goes to the parent of the physical path so far;
      - a component that is a link, inside the repo's physical top, prints `/<rel>` with no slash. The walk follows it;
      - the physical end, inside the top, prints `/<rel>/`. The top itself is exit 1, and an end outside the top, with
        no line printed, is exit 3;
      - `kc_specs_ignored` asks `GIT_LITERAL_PATHSPECS=1 git check-ignore -q` about every line (R29). It asks about an
        existing directory without its slash, and one that doesn't exist yet with it (R28). It is true only when
        every line is ignored, and an error from git reads as "not ignored";
      - functions only: nothing new runs when the file is sourced, because every hook sources it;
    - `bin/kit-info`: `cmd_specs_ignored` prints one `<repo><tab><line>` per line (`:561-579`). Its header comment, if
      the wording changes; the `--help` range only if the header's length changes;
    - `lib/hawthorne/run.sh`: `hw_exclude_line`, preflight's FAIL text (`:197-204`) and init's step (`:346-357`), only
      as far as printing every line takes. The step stays one command: one `printf '%s\n'` with each line as its own
      quoted argument, appended to the exclude file. Nothing else in the file;
    - `skills/hawthorne/SKILL.md`: the two in-place sentences (`:124-125`, `{{?AGENT_IN_PLACE}}`, and `:130-131`,
      `{{?AGENT_BY_PLACE}}`), each still one sentence (R30);
    - `skills/ship/SKILL.md`: the same two sentences (`:58-59`, `:66-67`), and step 1's "the line it prints"
      (`:19-20`, `{{?SPECS_UNTRACKED}}`), which becomes every line;
    - `ADAPTER.md`: the `kit-info specs-ignored` paragraph (`:251-254`), for one line per exclude line;
    - `docs/specs/core-pipeline-places/release-notes.md`: a CHANGELOG line for R27-R30, and finding 5 under Known
      limits (R31).

    Every skill edit is on a `{{?AGENT_IN_PLACE}}`, `{{?AGENT_BY_PLACE}}` or `{{?SPECS_UNTRACKED}}` line, so no
    default render changes, and `render-0.4.0.sha256` stays as it is (R31).
- deps: T10
- before committing, these locked suites must pass unchanged:
  - every `tests/test-pipeline-*.sh`: `test-pipeline.sh`, `-agents`, `-isolation`, `-keys`, `-places-review-r1`,
    `-render`, `-review`, `-rules`, `-ship`, `-ship-handoff`, `-skills` and `-specs-untracked`;
  - `test-hawthorne-specs-untracked.sh` and `test-kit-info-pipeline-places.sh` (tasks.md names these);
  - `test-kit-common.sh`, `test-config-trusted.sh` and `test-kit-fail-closed.sh` (they source `lib/common.sh`);
  - `test-contract.sh`, `test-moab.sh` (slow: start it first) and `test-hawthorne-preflight-stamp.sh`;
  - every `tests/test-install-*.sh`, `test-install.sh`, `test-slot-templates.sh` and `test-steps-docs.sh` (renders);
  - `test-release-files.sh` and `test-clean.sh`.
- risk: medium-high. `lib/common.sh` is sourced by every hook (parse cost only: the change is inside two functions).
  The check gates preflight and init under `SPECS_TRACKED=no`, and must stay fail-closed: a refusal or an error is
  "not ignored". It changes nothing under `yes`. Round 1's fix opened finding 1, which is why this fix gets its own
  guard round.

## S4's exit criteria, and what proves each

| # | criterion (campaign.md, S4) | proved by |
|---|---|---|
| 1 | every task done; `tests/run.sh` passes with shellcheck run | each task's `agent-verify fast`, the last on the stage branch after T10; then the lead's `agent-verify full` |
| 2 | at the defaults both mocks render byte-identical (brief 2: to 0.4.0), and `none`/`caller` with no unknown `{{KEY}}` | T5 (the fixture, both mocks, `none` and `caller`), T7 (`SPECS_TRACKED=yes`), T9 (empty `HANDOFF_TEMPLATE`); the verifier's `v0.3.2` render diff (brief 2 A) |
| 3 | the HEAD lock holds for an in-place implementer; `kit-info isolation` prints worktree or none, with and without `kit_isolation` | T3 (main checkout and worktree, both mocks); T5 (R6's table) |
| 4 | `kit-status handoff <slug>` prints numbered copy-ready steps from a template, per repo in a workspace | T9 (`steps_lint --generated`, the workspace scratch with two of three repos) |
| 5 | review with the Codex second opinion, and C-6 one more round; every confirmed finding fixed with a test or filed as a brief | the stage's wrap-up after T10, not a task: the reviewer on T2-T10, then a guard round on T3's probe and T5's fail-to-`none` |

## Night

S4 has 8 h (campaign Budget, D-3 C). These figures are measured, from the runs' JSON in `.agent/hawthorne/` in the
main checkout:
- task durations, from "started" to "done":
  - S1 (`run-20261126T233413Z`): 15, 19, 23, 33 and 24 min;
  - S2 (`run-20261127T033113Z`): 28, 16, 22, 43, 21 and 20 min;
  - S3 (`run-20261128T055628Z`): 32, 46, 24, 27, 29 and 26 min for core-verify-kit, and 24, 15 and 12 min for
    release-0-4-0;
  - S2d's two S tasks: 24 and 30 min;
- M and L tasks took 15-46 min, a mean of about 27;
- wrap-ups (full, review, fix round, guard round, verifier): 0.8 h (S1), 0.85 h and 2.3 h (S2), 1.3 h (S3's
  core-verify-kit).

Each task figure includes the test-writer, the implementer, the locked suites and one `fast` (about 5-6 min).

| step | estimate | running total |
|---|---|---|
| start: approval to the first task (measured 8-15 min) | 10 min | 0.2 h |
| T2 interface (M; S3 T2 32, S1 T2 15) | 30 min | 0.7 h |
| T3 probe (test only; S2d S tasks 24, 30) | 25 min | 1.1 h |
| T5 in-place agents (L; S3 T4 46, S2 T6 43) | 45 min | 1.8 h |
| T7 personal specs (L; `test-moab.sh` before committing adds about 5 min) | 45 min | 2.6 h |
| T9 hand-off renderer and verb (L; the move plus a new verb) | 50 min | 3.4 h |
| T10 release notes and read (S) | 15 min | 3.7 h |
| wrap-up: full in the background, reviewer and Codex, one fix round with fast, C-6's extra guard round, verifier (S3 1.3 h, S2 2.3 h) | 2.0 h | 5.7 h |
| **total** | **about 5.7 h, of 8 h** | |

- **What the total is.** It's an estimate from S1's, S2's and S3's measured figures, not a measurement of these tasks.
  It assumes brief 1 A is committed before prep. Without it the night parks at T5, after about 1.8 h.
- **The range is about 4.3-7.4 h.**
  - The low end takes the fastest measured figure for each step, with a 0.8 h wrap-up.
  - The high end takes 46 min for each L task and a 2.3 h wrap-up. It adds 30 min for a hook fix in T3, and one
    task retry (about 40 min).
- **What an overrun costs.** T10 runs last and is small; the morning can finish it. The wrap-up's extra guard round
  is what the budget protects. If the run is past 6 h when T10 finishes, the lead takes the review and the C-6 round
  before anything optional.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T2 | M | - | M2 | Interface: AGENT_ISOLATION, SPECS_TRACKED, HANDOFF_TEMPLATE, kit_isolation, derived names, docs, fixtures, mocks |
| T3 | M | - | M2 | HEAD-lock probe: an in-place implementer is refused its test-writer's committed test, as in a worktree |
| T5 | L | T2,T3 | M2 | In-place agents: isolation line, none/caller skill text, kit-info isolation, health |
| T7 | L | T5 | M2 | Personal specs: untracked text, kit-info specs-ignored, preflight and init exclude step |
| T9 | L | T7 | M2 | Hand-off from a template: steps_from_template in lib/steps.sh, kit-status handoff, ship text |
| T10 | S | T9 | M2 | Release notes' last lines and a final read of every render |
| T11 | M | T10 | M2 | Round 2's fixes: kc_specs_exclude component walk, literal check-ignore, in-place HEAD check (D-10 A) |

Critical path: T3 → T5 → T7 → T9 → T10 → T11 as `kit-status` computes it (T2 and T3 are both M and both feed T5;
checked by importing this index into a scratch repo before T11 was added). T3 has no dependency and runs second, so a
hook change is known early.

T11 was added at S4's check-in (D-10 A) and runs in S5, not S4: first in that stage, alone in this spec, followed by
this spec's one guard review round with the Codex second opinion. S4's tables above (exit criteria, Night) are S4's;
S5's are in core-status-people's plan.md.

```mermaid
graph TD
  T2["T2 interface (M)"] --> T5["T5 in-place agents (L)"]
  T3["T3 HEAD-lock probe (M)"] --> T5
  T5 --> T7["T7 personal specs (L)"]
  T7 --> T9["T9 hand-off renderer and verb (L)"]
  T9 --> T10["T10 release notes, final read (S)"]
  T10 --> R["wrap-up: full, review + Codex, C-6 guard round, verifier"]
  R --> T11["T11 round 2's fixes (M), S5"]
  T11 --> R2["S5: T11's guard review round + Codex, verifier"]
  B1["brief 1 A: the user's locked-test edit, before prep"] -.-> T5
```
