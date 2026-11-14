# user-steps: plan

Stage S1 of the `core-workflow` campaign, sharing the night with `core-hooks`. Three tasks, run in series. Each task is
tests first (the test-writer owns only the task's test files and fixtures), then the implementation (the implementer
owns the rest of the task's files). Hawthorne runs one foreground task at a time.

## Open questions
None that needs a decision. Every question this plan raised is settled by the decision logs:
- user-steps D-1 (fenced step format) and D-2 (`.agent/actions/`, key `ACTIONS_DIR`): decided.
- core-workflow D-1 (the test-suite files are locked; mocks take additions only), D-3 (A: the guard refuses action
  scripts, built by core-hooks), D-5/D-7 (A: key lists come from `tests/fixtures/kit-info-*.tsv`): decided. D-5's
  one-time edit of `tests/test-kit-info.sh` is on main (commit d9dca96), so T2 needn't park on it.
- No production action: nothing deploys, migrates or needs an env var (design.md, "Production actions").
- No milestones (requirements.md leaves the table empty on purpose), so no task is on a milestone's critical path.

What a script can't check, as the spec says: whether agents follow R2–R10 in chat. T2's test checks that the rule
says each of them and that its examples pass the checker; following it is a matter for review.

### Two corrections to tasks.md, forced by decisions already made (not open)
1. **The full-kit fixture gets the default, not "a set value".** tasks.md T2 says to add "a set value to the full-kit
   fixture". That fixture holds what `kit-info` prints for the demo adapter written inside `tests/test-kit-info.sh`
   (:42-98), which D-1 locks and which doesn't set `ACTIONS_DIR`. So both fixtures get `ACTIONS_DIR	.agent/actions`
   (a tab between), right after the `PROPOSALS_DIR` line; any other value fails test-kit-info.sh. The non-default
   value is checked through the workspace mock (`.agent/for-you`) in `tests/test-steps-docs.sh`, as design.md says.
2. **Lint step lists, not whole skill files.** R22 asks that the hawthorne and moab skills' step blocks pass
   `steps_lint`. A whole `SKILL.md` fails it on its YAML front matter (a `---` straight after the `description:` line
   trips `no blank line before ---`). T2's test extracts each step list (from the `---` before a `**Step 1 — ` header
   to the `---` after its last step) and lints that.

## Shared with core-hooks tonight (for the lead to reconcile)
reconcile.md §3 sets the S1 order: **user-steps T1, T2 → core-hooks T1–T9 → user-steps T3**. Files both specs edit,
one task at a time:

| file | user-steps | core-hooks | note |
|---|---|---|---|
| `lib/adapter.sh` | T2: one `KA_KEYS` line after `PROPOSALS_DIR` | T1: five `KA_KEYS` lines | different hunks |
| `tests/fixtures/kit-info-defaults.tsv`, `-full.tsv` | T2: one line each | T1: five lines each | `KA_KEYS` order in both |
| `tests/mocks/workspace/kit/adapter.conf` | T2: `ACTIONS_DIR=.agent/for-you` | T1: its additions | additions only (D-1) |
| `ADAPTER.md` | T2: the key row; T3: the template grammar (after line 92) | T1: "Kit hooks" table; T8: prose | four edits, serial |
| `README.md` | T3: `steps.sh` on the `lib/` layout line | T8: `kit-*.sh` on the same `lib/` line and `hooks/` | **the same line**: merge conflict if not serial |

Not shared, as far as both specs say: `rules/CORE-RULES.md`, `skills/*/SKILL.md`, `templates/morning-actions.txt` and
`lib/hawthorne/report.sh` are user-steps only (core-hooks' "Changes" list, requirements.md:198-209, names none of
them). `tests/test-contract.sh` is locked and neither spec edits it: user-steps T3 copies its harness into a new file,
and core-hooks T9 drives the run guard from its own new file. `lib/hawthorne/` is touched by both, in different files
(`report.sh` here, `policy.sh` in core-hooks T9). core-hooks T6 and T9 read `ACTIONS_DIR`, which T2 adds.

## Rules every task follows
- New test files need the executable bit: `tests/run.sh` runs each `tests/test-*.sh` directly, and the Write tool
  creates files mode 0644. `chmod +x` the file after writing it.
- New tests source `tests/lib.sh` and print its `# tests` totals, like the existing ones. They need no git history of
  this repo (AGENTS.md, Traps). Write fixtures that name a deploy command or env file with the file tools.
- Under `pipefail`, capture output first, then grep it (AGENTS.md, Traps).
- No existing `tests/test-*.sh`, `tests/lib.sh`, `tests/run.sh` or `tests/stub-claude.sh` changes (D-1). An edit there
  is parked, never made.
- `agent-verify fast` runs `tests/run.sh` (`EXTRA_FAST_CMD`), so it includes shellcheck (`/usr/bin/shellcheck` is on
  PATH here). A "NOT RUN" line for shellcheck means the S1 exit criterion isn't met.
- No `full` step is needed by any task: there is no build. The lead runs `agent-verify full` on the stage branch for
  the scanners after merging.

## Tasks

### T1
- `goal`: the checker and the emitters, `lib/steps.sh` (R12, R13, R14, R15)
- `size`: M (about 90 lines of library and 150 of tests)
- `milestones`: none
- `owns`:
  - test-writer: `tests/test-steps.sh` (new), `tests/fixtures/steps/*` (new, if the cases live in files rather than
    in the test)
  - implementer: `lib/steps.sh` (new)
- `deps`: none
- `verify`: `bash tests/test-steps.sh && agent-verify fast`. `tests/test-steps.sh` covers every problem string in design.md's list, `--generated`, ignored fences,
  `steps_count` on 0, 1 and 3, the emitters, and the R13 property with `RANDOM=13` over 200 lists and six mutations
  each; then `agent-verify fast` passes with shellcheck run
- `risk`: low. A new sourced library nothing calls yet. Watch: the header's em dash (U+2014) must match as bytes
  under any locale (awk with `LC_ALL=C` is safe); `steps_lint` must define nothing beyond its functions, `STEPS_N`
  and `STEPS_HEADER_ERE` (R15); the property test must be deterministic.

### T2
- `goal`: the rule in CORE-RULES, the `ACTIONS_DIR` key, and the four skills pointing at it (R1–R11, R22, R23, R25,
  R26)
- `size`: M (about 40 lines of rule text, 30 of skill edits, 5 of key and mock lines, 120 of tests)
- `milestones`: none
- `owns`:
  - test-writer: `tests/test-steps-docs.sh` (new)
  - implementer: `lib/adapter.sh` (the one `KA_KEYS` line, after `PROPOSALS_DIR`), `ADAPTER.md` (the key row, next
    to `PROPOSALS_DIR`'s at :53), `tests/mocks/workspace/kit/adapter.conf` (one added line), `rules/CORE-RULES.md`,
    `skills/hawthorne/SKILL.md`, `skills/moab/SKILL.md`, `skills/status/SKILL.md`, `skills/decide/SKILL.md`, and one
    added line each in `tests/fixtures/kit-info-defaults.tsv` and `tests/fixtures/kit-info-full.tsv` (both
    `ACTIONS_DIR	.agent/actions`: correction 1 above)
- `deps` (must merge first): T1
- `verify`: `bash tests/test-steps-docs.sh && agent-verify fast`. `tests/test-steps-docs.sh` covers (tasks.md T2's list, plus: the rule names `<what goes here>`,
  `(in your own terminal)`, "heredoc" and the lead, for R4, R5, R6 and R8; step lists linted as in correction 2),
  `tests/test-kit-info.sh` and `tests/test-contract.sh` pass unchanged, `tests/test-clean.sh` passes, then
  `agent-verify fast` passes with shellcheck run
- `risk`: medium. `lib/adapter.sh` and `rules/` are risk paths (`RISK_PATHS`: adapter, rules), and CORE-RULES loads in
  every session of every kit (R1's 330-word cap). The key's fixture lines must sit in `KA_KEYS` order, and core-hooks
  T1 edits the same files right after this task. The rule's "the shell guard refuses yours" describes core-hooks' guard
  (D-3), which lands later the same night.

### T3
- `goal`: the morning report in step blocks, and the template's `step:` and `note:` lines (R16–R21, R24)
- `size`: L (about 90 lines in `report.sh`, 20 across the template, ADAPTER.md and README.md, and 250 of tests). It
  can't be split: until `hw_section_actions` emits steps, any step `hw_actions_for` emitted would sit inside the old
  fence, and most of the test lines are the run harness both halves would need.
- `milestones`: none
- `owns`:
  - test-writer: `tests/test-steps-report.sh` (new), `tests/fixtures/steps-report/*` (new: 0.2.3's fence lines per
    scenario, minus the comments R17 moves)
  - implementer: `lib/hawthorne/report.sh`, `templates/morning-actions.txt`, `ADAPTER.md` (the template grammar under
    "The morning-actions template takes", :92 today), `README.md` (`steps.sh` on the `lib/` layout line)
- `deps` (must merge first): T1, T2. Also, outside this spec: core-hooks T1–T9 (reconcile.md §3), for `ADAPTER.md` and `README.md`
- `verify`: `bash tests/test-steps-report.sh && agent-verify fast`. `tests/test-steps-report.sh` covers (tasks.md T3's list: web mock with remote and evidence, no remote,
  workspace mock, then campaign, partial and no-evidence by jq edits of the run file, each `## Morning actions`
  linted with `steps_lint --generated` and its fence lines compared to the fixture; the `step:`/`note:` template; the
  core template's three steps, the third manual; the missing template), then `agent-verify fast` passes with
  `tests/test-contract.sh` and `tests/test-moab.sh` unchanged and shellcheck run
- `risk`: medium-high. It changes the report every Hawthorne run writes and Moab's check-in copies
  (`lib/moab/checkin.sh:52`, which must not change). Locked tests read it: test-contract.sh:143-144, :184-195 (the
  cleanup's first ```` ```bash ```` block under `### Clean up` is run as written) and :254-257, test-moab.sh:235.
  Every command line must stay byte for byte (R17). `report.sh` must source `lib/steps.sh` itself (`bin/` must not
  change), with a `# shellcheck source=` line. Emitters run in the caller's shell, never in `$(...)`, or `STEPS_N` is
  lost (design.md).
- Notes: the test-writer can capture each scenario's 0.2.3 lines by running the report as it is on main before T3's
  implementation, then removing the comments R17 lists. The fixtures must not be built from git history at test time.

## Task index
| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | M | - | - | The checker and the emitters, lib/steps.sh (R12-R15) |
| T2 | M | T1 | - | The Copy-ready steps rule, the ACTIONS_DIR key and the skills (R1-R11, R22, R23, R25, R26) |
| T3 | L | T1,T2 | - | The morning report in step blocks, and the template's step: and note: lines (R16-R21, R24) |

## Order for the night
user-steps T1 → user-steps T2 → core-hooks T1 to T9 → user-steps T3. The arrow from core-hooks T9 to T3 is the
reconcile order for shared files, not a dependency kit-status can record.

```mermaid
graph LR
  T1 --> T2
  T1 --> T3
  T2 --> T3
  T2 -.->|ACTIONS_DIR| CH6[core-hooks T6]
  T2 -.->|ACTIONS_DIR| CH9[core-hooks T9]
  CH1[core-hooks T1..T9] -.->|shared ADAPTER.md, README.md| T3
```
