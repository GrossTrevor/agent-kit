# core-0-6-1: 0.6.0's follow-ups and the run-safety fixes

The v0.6.1 rows of `docs/specs/roadmap-1-0/` (K-1 to K-10, FB-1 to FB-4). A patch release: it only fixes or tightens,
and adds no adapter key or function (roadmap R2). Cutting the release is a separate small spec, release-0-6-1
(roadmap REL-0.6.1), as for 0.4.0 to 0.6.0.

**Status:** draft, 2026-11-30, for the user's approval.

**Open decisions** (briefs in `docs/proposals/core-0-6-1-D-*.md`; the hand-off's step files them into this spec's
decisions.md):
- **D-1:** may the user make K-2's locked edit to `tests/test-kit-info.sh` (two lines, patch ready)? Blocks T11, T12.
- **D-2:** K-7: an enable note with a one-line locked edit, or leave it a known limit? Blocks T9, T10.
- **D-3:** FB-3: init refuses a done-but-unmerged task, or keeps it pending? Blocks T5, T6. Reversible; it can take
  its default.

The spec is written to each recommendation (D-1 A, D-2 A, D-3 A).

**Already decided:** core-enable-personal D-5 A (K-4), D-6 A with D-4 A (K-5, the user's locked edit of 12 assertions:
patch `docs/proposals/core-0-6-1-K-5-locked-edit.patch`), core-hawthorne-fold D-6 A (K-6), and the three bugs of
`docs/proposals/core-0-4-0-followups.md`, filed for 0.6.1 by the user at core-0-4-0's close (K-1, K-2, K-3).

## Context

**The problem.** 0.6.0's campaign left three bugs that each have a workaround lesson in AGENTS.md or CLAUDE.local.md,
four enable decisions the user made for 0.6.1, and known limits in verify and kit-status that read the wrong thing in
workspaces. INBOX-2's triage (2026-11-29) also found four run bugs:
- unattended Hawthorne leads accept messages from the user's other sessions;
- a ship branch made mid-run starts from wherever the base is now;
- init silently drops a task that's done but not merged;
- subagents chain `git add && git commit`, which the gate denies: 51 denials in `.agent/hawthorne/gate.log`.

**Who it's for:** every kit that runs Hawthorne or enables with `ENABLE_PRECOMMIT=gitdir`. The work kit is waiting on
the enable fixes. The web kit is hitting the run bugs.

**Why now:** these are the first rows of the roadmap. They fix what 0.6.0 shipped before features build on it. The
cross-session gap is live: per Claude Code's docs, an auto-mode session with no `crossSessionInbound` set *delivers*
messages from the user's other sessions (https://code.claude.com/docs/en/cross-session-messaging, read 2026-11-30).

## Requirements

### The plan reader (K-1)
- R1. WHEN `hawthorne init` files a plan's `verify:` lines THE run SHALL take the current task only from a Markdown
  heading whose first word after the `#`s is a task id (`### T3`, `### T3: title`, `### T3 — title`). A heading that
  names no task SHALL clear it. Bullets and bold lines SHALL NOT change it.
- R2. [PROPERTY] For every `docs/specs/*/plan.md` on main, the verifies R1 files SHALL equal 0.6.0's, except
  core-0.3.1's T3, T7, T13 and T15, which SHALL move from T2, T6, T12 and T14 to their own tasks.

### Template conditions (K-2, D-1)
- R3. WHEN a template line starts with more than one `{{?KEY}}` or `{{!KEY}}` prefix THE renderer SHALL keep the line
  only if every condition holds, strip every prefix, and exit 2 naming an unknown key in any of them, the second
  included.
- R4. [PROPERTY] With every key at its default, every rendered template SHALL be byte-identical to 0.6.0's on both
  mocks. This covers K-2's own change; FB-2 and FB-4 update `tests/fixtures/render-0.4.0.sha256` in their own
  commits.
- R5. THE ship skill's three per-repo lines (`skills/ship/SKILL.md:10`, `:87`, `:173`) SHALL render only when
  `WORKSPACE` is set and agents aren't in place (`{{?WORKSPACE}}{{!AGENT_IN_PLACE}}`, WORKSPACE first), with in-place
  variants of `:10` and `:87`. THE in-place workspace render SHALL hold none of the strings
  `tests/test-pipeline-isolation.sh:251-283` refuses.

### The run guard (K-3)
- R6. WHEN a command that `hw_touches_base` checks runs in a repo whose git common dir isn't one of the run's repos'
  THE gate and the run guard SHALL NOT refuse it for a branch named like the base. A linked worktree of a run repo
  shares its common dir and SHALL still be checked. IF the run's own common dir can't be read THEN they SHALL refuse.
- R7. THE hook-skip rule SHALL NOT match a `-n` that is only inside quoted text, such as a commit message. It SHALL
  still match `-n` as an option outside quotes, inside a `bash -c '…'` string, and anywhere on a line the quote
  scanner can't parse (an unbalanced quote, `$'…'`).
- R8. Every K-3 case SHALL have a case on both sides, on both hooks, in a new test file. Every case in
  `tests/test-contract.sh` and `tests/test-contract-fold.sh` SHALL pass unchanged.

### Dirty-tree reads (K-6)
- R9. WHEN a changed path's name holds a newline THE `hw_tree_dirty` and `hw_repo_dirty` SHALL print a non-empty line
  for it, so fold, preflight, start and resume all read the tree as not clean. Every other path SHALL print as in
  0.6.0.

### Enable and health (K-4, K-5, K-7, K-8)
- R10. (K-5) WHEN a repo's effective hook holds R6's line and `<git hooks dir>/<KIT_NAME>-pre-commit` is missing, not
  executable, or not the current render THE `kit-info health` SHALL print one FAIL pre-commit line naming that file and
  exit 1. A non-executable one SHALL also get a numbered `chmod` step.
- R11. (K-4) WHEN `core.hooksPath` comes from the global or system git config THE enable SHALL print a step whose line
  runs the companion only when it exists. THE health SHALL accept a hook holding that guarded line as a whole line,
  but only when the hooks path comes from one of those two scopes. A local hooks path SHALL behave as in 0.6.0.
- R12. (K-7, D-2 A) WHEN `ENABLE_PRECOMMIT=hookspath` sets `core.hooksPath` and the repo's `hooks/pre-commit` (a file
  or a link) exists THE enable SHALL add a note naming it, containing "stops running once core.hooksPath is set", and
  SHALL leave the file as it was. This amends core-enable-personal R5's "as in 0.5.0" for this note only.
- R13. (K-8) THE enable and health SHALL close each core-enable-personal review s7b r2 finding:
  - R2-1: check every worktree whatever the main worktree's hooks path;
  - R2-2: list worktrees NUL-separated; FAIL or refuse a listed path that isn't a directory, unless git marks it
    prunable;
  - R2-3 and S7B-4: read a line as ending the hook when it starts with `exit`, `return` or an `exec` of a command;
  - R2-4: FAIL or refuse a hooks path that holds a newline;
  - R2-5: link with `ln -T --`;
  - R2-6: after a failed `git add`, report which paths are staged and which aren't.
- R14. [PROPERTY] In both enable modes, an existing hook SHALL never be moved, overwritten, chmodded or deleted
  (core-enable-personal R7), over the new starting states (a global or system hooks path, a shadowed hook).

### Kit verify modes (K-9)
- R15. WHEN `VERIFY_FAST_MODE` or `VERIFY_FULL_MODE` holds whitespace of any kind THE driver and health SHALL treat
  each word as reserved, so `quick<TAB>-v` makes `quick` unknown to both (exit 2, no stamp). `agent-verify --help`
  SHALL list no reserved name.
- R16. THE audit's value and env-file rows SHALL escape tab, newline, carriage return and backslash in a path, so each
  row has four columns. Its `git grep` SHALL ignore the user's `grep.column` and `color.grep` settings.

### Workspaces (K-10)
- R17. WHEN `agent-verify` runs the value rules in a workspace THE vendored list SHALL be the current repo's, with or
  without `-v`. A repo's `VENDORED_PATHS` SHALL never exempt another repo's files.
- R18. WHEN `kit-status --check` decides which repos a workspace plan touches THE check SHALL read repo paths only from
  `- owns:` bullets and their continuation lines. A plan with no `owns` line SHALL be read whole, as in 0.6.0.

### Run safety (FB-1 to FB-4)
- R19. (FB-1) THE run overlay SHALL set the top-level `"crossSessionInbound": "refuse"`. `hawthorne lint-overlay`,
  `approve`, `start` and `resume` SHALL refuse an overlay without it, or with any other value. The message SHALL name
  the key and the fix (`hawthorne overlay`, then approve again).
- R20. (FB-2) `hawthorne next` SHALL give a `start` field: the stacked branch when the spec has one, else the run's
  `base_sha` (a per-repo object in a workspace). The Hawthorne skill SHALL cut a new ship branch from `start`, never
  from the base by name. `from` SHALL be unchanged.
- R21. (FB-3, D-3 A) WHEN `hawthorne init` finds a task that is done, whose recorded branch exists and isn't an ancestor
  of the run's start point for that spec (the existing ship branch, else `--from`, else the base) THE init SHALL refuse
  before writing anything. The message SHALL name the spec, the task and the branch, and offer both fixes (merge it,
  or `--from`). A done task with no recorded branch, or a branch that's gone, SHALL count as merged, as in 0.6.0.
- R22. (FB-4) THE rendered implementer and test-writer SHALL say: one git command per Bash call, never chained with
  `&&`, `;` or `|`. This SHALL hold in every isolation mode. The gate stays as it is.

### Across the spec
- R23. THE release SHALL add no adapter key or function. With every key at its default, every test file in 0.6.0 SHALL
  pass unchanged, apart from the user's locked edits: K-5's (core-enable-personal D-6 A), K-2's (D-1) and K-7's (D-2).
- R24. Every new test file SHALL be mode 100755, `shellcheck -x -S style` clean from the repo root (shellcheck 0.11),
  and free of twelve-digit runs. A test that reads `docs/specs/` SHALL skip without it.
- R25. THE spec's `release-notes.md` SHALL hold its CHANGELOG lines for release-0-6-1. It SHALL name each behaviour
  change:
  - K-5's WARN becomes a FAIL;
  - FB-1's overlays need approving again;
  - FB-3's refusal;
  - K-1's moved verifies;
  - K-7's note;
  - the run guard reading fewer false refusals.
- R26. THE two workaround lessons SHALL go once their fixes land: AGENTS.md's "Template conditions don't stack" and "A
  plan's `verify:` goes straight under its task heading". The user removes CLAUDE.local.md's "run guard misreads"
  lesson, since that file isn't tracked.

## What changes, and what must not

- **Changes:**
  - `lib/hawthorne/run.sh`, `policy.sh`, `overlay.sh`, `session.sh`; `hooks/hawthorne-gate.sh` and
    `hooks/hawthorne-guard.sh` (`hw_touches_base`'s arguments);
  - `bin/kit-info`, `tools/kit-enable.sh`, `lib/common.sh`;
  - `bin/agent-verify`, `lib/verify/audit.sh`, `lib/verify/scan.sh`, `lib/status/check.sh`;
  - `skills/ship/SKILL.md`, `skills/hawthorne/SKILL.md`, `agents/implementer.md`, `agents/test-writer.md`;
  - ADAPTER.md, AGENTS.md, `tests/fixtures/render-0.4.0.sha256`, new test files.
- **Must not change:**
  - `lib/adapter.sh`'s key and function tables;
  - every locked test outside the three approved edits;
  - `templates/settings.json`;
  - the mocks (additions only, and none are expected).

## Out of scope

- The 0.6.2 rows: the guard-hardening known limits G-1 to G-13, including the env-file rule's heredoc false
  positives.
- The `--no-verify` and `core.hooksPath` alternatives of the hook-skip rule also match inside quoted text. They fail
  closed today; noted, not fixed (K-3 changes only the `-n` reading the follow-up names).
- Limiting `branch -D/-f/-m <base>` and `switch -C <base>` to the run's repos.
- K-7 as a health WARN, and core-enable-personal D-2 B (an older render at E as a WARN).
- Cutting the release (VERSION, CHANGELOG, MIGRATION, release-check): release-0-6-1.

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved, D-1 to D-3 answered, and the user's locked edits (K-5, and K-2 and K-7 if approved) on main | 2026-12-01 |
| M2 | Every task done, with the extra review round for the guard, overlay and enable changes | 2026-12-02 |

The dates are the user's (2026-11-30): the roadmap's v0.6.1 target.
