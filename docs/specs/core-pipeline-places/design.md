# core-pipeline-places: design

Code cited is main at `d4ead25` (cut 1's S1 and S2). S2b and S3 land first, so re-read the line numbers at planning.

## 1. In-place agents (C-6; R1-R8)

**Rendering.** `agents/test-writer.md` and `agents/implementer.md`, line 5:
```text
{{?AGENT_IN_WORKTREE}}isolation: worktree
```
- At the default, the line renders exactly as today's, so R2 holds byte for byte.
- `bin/kit-info`'s `is_derived` gains `AGENT_IN_WORKTREE`, `AGENT_IN_PLACE`, `AGENT_BY_PLACE` and `SPECS_UNTRACKED`.
  `render_value` prints `yes` or nothing for each, from `ka_get AGENT_ISOLATION` and `ka_get SPECS_TRACKED`.

**The skills.**
- `skills/ship/SKILL.md` steps 4-6 and the cleanup step get `{{?AGENT_IN_PLACE}}` and `{{?AGENT_BY_PLACE}}` lines
  next to the worktree text. The worktree text itself becomes `{{?AGENT_IN_WORKTREE}}` only where it's false in place:
  "worktrees, background, at most 5 in flight", the scratch worktree for mutations, and the cleanup step.
- The in-place form of step 5, one task at a time, on `<BRANCH_PREFIX><slug>` in the main checkout of each repo:
  1. `kit-status set … task <id> start`;
  2. the test-writer, which commits `test(<id>)`;
  3. the implementer, which commits `feat(<id>)`;
  4. `{{VERIFY_CMD}} {{VERIFY_FAST_MODE}}`;
  5. `kit-status set … task <id> done --branch <BRANCH_PREFIX><slug>`.
  The mutations check runs on a scratch copy of the files (`cp`), reverted after.
- The `caller` form: before each spawn, run `kit-info isolation <the repo root the task changes>`. On `worktree`, the
  step as today, passing `isolation: worktree` on the spawn. On `none`, the in-place form for that task. A task in
  place waits for every worktree task touching the same repo to merge first.
- `skills/hawthorne/SKILL.md`: the run already runs one foreground task at a time (its line 79). Its worktree lines get
  the same three-way text, and `--check`'s subjects (`feat(<task-id>)`, `test(<task-id>)`) stay as they are (AGENTS.md).

**`kit-info isolation [<dir>]`.**
```text
mode = ka_get AGENT_ISOLATION
worktree | none → print it; exit 0        (the function isn't called: R6's last line)
caller   → root = the git toplevel of <dir> (or <dir> itself when it isn't in a repo)
           ka_has kit_isolation || { print worktree; exit 0 }      (health FAILs this shape: R8)
           out = ka_call kit_isolation <root>; rc
           rc 0 and out ∈ {worktree, none} → print out
           rc 3 → print worktree
           else → warn "kit_isolation <root>: exit <rc> (<out>): running in place"; print none
```
Health's `health_adapter_fns` probes `kit_isolation` on the kit root once, in the same table, and checks the key's
value.

**The probe (R7).** `tests/test-kit-guard-tests-inplace.sh`, on both mocks:
- A scratch repo has a base with `tests/old.test.js`. On branch `<prefix>x`, a commit adds `tests/new.test.js`, which
  is the test-writer's commit.
- Edits are fed to the hook, with `cwd` the main checkout and no worktree anywhere:
  - an Edit of `tests/new.test.js` with `agent_type` = the implementer → exit 2, "committed by the test-writer";
  - the same edit with no agent type → allowed (the test-writer's own follow-up);
  - an Edit of `tests/old.test.js` by anyone → exit 2;
  - a new, uncommitted `tests/third.test.js` by the implementer → allowed, as in a worktree.
- A worktree copy of the same cases gives the same answers, which proves R7's "as one in a worktree is". If a case
  differs, the task stops and reports; the fix only tightens (Delegation).

## 2. Personal specs (C-7; R9-R14)
- **The text.** The ship skill's step 1 gets a `{{?SPECS_UNTRACKED}}` sentence in place of "the spec … committed on the
  base branch". Step 3's commit of `plan.md` and `decisions.md`, and step 10's commit of `decisions.md`, become
  `{{!SPECS_UNTRACKED}}` lines.
- **Agent briefs.** Each agent's spec-path line gets a `{{?SPECS_UNTRACKED}}` variant: "Read the spec at the absolute
  path the lead gives you (the main checkout's `{{SPECS_DIR}}/<slug>/`); never commit anything under it."
- **The ignore check (R12).** A shared helper `kc_specs_ignored <repo>` runs `git -C <repo> check-ignore -q
  <SPECS_DIR>/`. It is true when `SPECS_DIR` is outside the repo, or when the repo is the workspace root and isn't a
  git repo.
  - `hawthorne init` refuses on false, with a numbered step: append `<SPECS_DIR>/` to that repo's
    `.git/info/exclude`.
  - The ship skill's step 1 runs `kit-info specs-ignored` (R12).
  - The step is an action-script step, because the append is a redirect (CORE-RULES "Copy-ready steps").
- **init (R13).** `hw_spec_cat` already reads the live copy. A check in init that requires `git ls-files` on the spec
  is skipped under `SPECS_TRACKED=no`. The planner confirms whether one exists, and if none does, R13 is a test only.

## 3. Hand-off steps (C-8; R15-R19)
- **The renderer.** `hw_actions_for` and `hw_flush_buf` move from `lib/hawthorne/report.sh:86-126` into `lib/steps.sh`
  as `steps_from_template <template> <slug> <title> <ship> <base> <evidence or -> <repo> <review-unit>`. The template
  is now an argument, not `MORNING_ACTIONS_TEMPLATE`. `report.sh` calls it with the morning key, so its output doesn't
  change (R17): `tests/test-hawthorne-report*.sh` must pass unchanged.
- **`kit-status handoff <slug>`** (`lib/status/handoff.sh`):
  - `view_json` gives the title, the ship branch and the evidence path. In a workspace, it loops over the repos where
    the ship branch exists, base per repo, as `hw_section_actions` does.
  - `steps_reset` happens once, so the numbering runs across repos.
  - It ends with `steps_end`.
- **The skill.** Step 10 and "## Hand-off steps" get a `{{?HANDOFF_TEMPLATE}}` line: run `kit-status handoff <slug>`,
  and paste its steps as printed. The built-in push and browser steps become `{{!HANDOFF_TEMPLATE}}`.
- **The help ranges.** `bin/kit-status`'s header gains the `handoff` line, and `bin/kit-info`'s gains `isolation` and
  `specs-ignored`. Each `--help` range in AGENTS.md moves by the lines added, in the same commit (R23).

## 4. Interface (R20-R24)
- `KA_KEYS`:
  - `"AGENT_ISOLATION|s|worktree|worktree, none or caller: where the test-writer and implementer run"`
  - `"SPECS_TRACKED|s|yes|no: specs are personal, read from the main checkout and never committed"`
  - `"HANDOFF_TEMPLATE|s||steps /ship's hand-off prints through kit-status handoff (empty: the built-in push steps)"`
- `KA_FUNCTIONS+=(kit_isolation)  # 0.5.0`.
- Mocks, additions only:
  - the workspace mock: `AGENT_ISOLATION=caller` and a `kit_isolation` that answers `none` for a repo with a
    `.demo/in-place` marker;
  - the web mock: `HANDOFF_TEMPLATE=@KIT@/handoff.txt`, holding a two-step template with a `note:` line.
  - If the workspace mock's value changes a locked render test, that case moves to a scratch copy (R21).

## Authorization: who may do what
- Unchanged. The test guard's HEAD lock is the one boundary this touches (R7). A run's forbidden list doesn't change.
- Hand-off text is for the human. No agent runs it, and kit-status prints it without running it.

## State machine
None.

## Failure modes
| failure | effect |
|---|---|
| `kit_isolation` crashes or prints something else | `none`, a warning, and a health FAIL |
| `caller` without `kit_isolation` | health FAIL; `kit-info isolation` prints `worktree` |
| `SPECS_TRACKED=no` and `SPECS_DIR` isn't ignored | /ship and init stop with the exclude step (R12) |
| `HANDOFF_TEMPLATE` names a missing file | `kit-status handoff` exits 2; health FAILs |
| an in-place implementer edits its test-writer's committed test | refused, as in a worktree (R7) |

## Security and privacy
- R7 is the guard this piece relies on, proven by a test, not assumed (plan C-6's risk).
- Personal specs stay out of git (R12): the check stops a commit from picking them up.

## Formal model
Not needed: the in-place flow is sequential.
