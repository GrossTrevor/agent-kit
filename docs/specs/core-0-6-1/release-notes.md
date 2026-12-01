# core-0-6-1: release notes

The CHANGELOG lines for release-0-6-1 (which owns CHANGELOG.md, VERSION, README.md and MIGRATION.md), the new test
files, the user's locked edits, a migration note and the known limits. Built from the requirements (R1 to R26) and the
merged `feat(Tn)` commits of this spec.

## CHANGELOG lines

A patch release: it only fixes or tightens. It adds no adapter key and no adapter function (R23).

**Behaviour changes**
- **K-5: a broken companion pre-commit is a FAIL, not a WARN** (core-enable-personal D-6 A). When a repo's effective
  hook holds the companion line and `<git hooks dir>/<KIT_NAME>-pre-commit` is missing, not executable, or not the
  current render, `kit-info health` prints one FAIL pre-commit line naming that file and exits 1. A non-executable one
  also gets a numbered `chmod` step. `enable` never chmods it.
- **FB-1: every 0.6.0 overlay needs approving again.** The run overlay now sets the top-level
  `"crossSessionInbound": "refuse"`, so an unattended lead no longer accepts messages from the user's other
  sessions. `hawthorne lint-overlay`, `approve`, `start` and `resume` refuse an overlay without it, or with any other
  value, and the message names the key and the fix (`hawthorne overlay`, then approve again).
- **FB-3: `hawthorne init` refuses a task that is done but not merged** (core-0-6-1 D-3 A). A done task whose recorded
  branch exists and isn't an ancestor of the run's start point for that spec (the existing ship branch, else `--from`,
  else the base) stops init before it writes anything. In a workspace every repo that has the branch is checked. The
  message names the spec, the task, the branch and (in a workspace) the repo that lacks it, and offers both fixes:
  merge it, or pass `--from`. A done task with no recorded branch, or a branch that's gone, still counts as merged.
- **K-1: four of core-0.3.1's verifies move to their own tasks.** `hawthorne init` takes the current task only from a
  Markdown heading whose first word after the `#`s is a task id; a heading that names no task clears it, and bullets and
  bold lines no longer change it. core-0.3.1's T3, T7, T13 and T15, which 0.6.0 filed under T2, T6, T12 and T14, now
  belong to themselves. Every other plan on main reads as it did.
- **K-7: `enable` notes a `hooks/pre-commit` that `core.hooksPath` silences.** With `ENABLE_PRECOMMIT=hookspath`, when
  the repo's `hooks/pre-commit` (a file or a link) exists, `enable` adds a note naming it and saying it "stops running
  once core.hooksPath is set". The file is left as it was.
- **The run guard refuses less by mistake** (K-3). The gate and the run guard check a command for a branch named like
  the base only in the run's own repos, so a scratch repo on a base-named branch is no longer refused (a linked
  worktree of a run repo is still checked, and an unreadable run common dir still refuses). The hook-skip rule no
  longer matches a `-n` that is only inside quoted text such as a commit message; it still matches `-n` as an option
  outside quotes, inside a `bash -c '...'` string, and on any line the quote scanner can't parse. `kit-info forbidden`
  gets one note line; the entry's label and pattern are unchanged.
- **The run guard knows the run's checkout and bounds its cost.** Both Hawthorne hooks take the run's checkout from
  `CLAUDE_PROJECT_DIR` when it is an absolute directory holding the run and the call's cwd is inside it (or in one of
  the run's repos); else from the call's cwd, as before. So a command run from a scratch repo nested inside the
  checkout can't commit onto the base. A `cd <dir> && …` always checks `<dir>`, whatever follows; a leading `cd` the
  guard can't split, followed by a git command that changes a branch, is refused. A command over 32768 characters or
  with 300 or more lines is refused unread (write it to a file under `.agent/tmp/` and run that). Above 4096
  characters a line isn't quote-scanned: any `commit` with a `-…n…` word on it is refused. The gate never allows what
  the guard refuses for size.

**Other fixes**
- **Template conditions stack** (K-2; core-0-6-1 D-1 A): a template line may start with several `{{?KEY}}` or `{{!KEY}}`
  prefixes. It is kept only if every condition holds, every prefix is stripped, and an unknown key in any of them exits
  2. With every key at its default the renders are byte-identical to 0.6.0's. The ship skill's three per-repo lines
  render only in a workspace whose agents aren't in place, with in-place variants of two of them.
- **Run fixes:** a path whose name holds a newline now reads a tree as dirty in `hw_tree_dirty` and `hw_repo_dirty`, so
  fold, preflight, start and resume refuse it (K-6). `hawthorne next` gives a `start` field (the stacked branch, else the
  run's `base_sha`, a per-repo object in a workspace) and the Hawthorne skill cuts a new ship branch from
  it, never from the base by name (FB-2).
- **Enable and health** (K-4, K-8): for a `core.hooksPath` from the global or system git config, `enable` prints a step
  whose line runs the companion only when it exists, once per hooks path, and `health` accepts that guarded line only
  for those two scopes, read per worktree; health's fix-up step prints the same guarded line for them (core-0-6-1
  D-4 A). A hook file reached through global or system scope from any checkout is shared: it gets the guarded line
  and one step everywhere. Worktree hooks are checked whatever the main worktree's hooks path; worktrees are listed NUL-separated, and a
  listed path that isn't a directory (unless git marks it prunable) FAILs or refuses; a hooks path holding a newline,
  trailing ones included, FAILs or refuses; a line starting with `exit`, `return` or an `exec` of a command reads as
  ending the hook, while an `exec` of redirections only (`exec 1>&2`, as in git's sample hook) doesn't; links use
  `ln -T --`; after a failed `git add`, `enable` reports which paths are staged and which aren't.
- **Kit verify modes** (K-9): `VERIFY_FAST_MODE` and `VERIFY_FULL_MODE` holding whitespace of any kind reserve each word,
  so `quick<TAB>-v` makes `quick` unknown to the driver and health (exit 2, no stamp). `agent-verify --help` lists no
  reserved name. The audit's value and env-file rows escape tab, newline, carriage return and backslash in a path, so
  each row has four columns, and its `git grep` ignores the user's `grep.column` and `color.grep` settings.
- **Workspaces** (K-10): the value rules' vendored list is the current repo's, with or without `-v`, and one repo's
  `VENDORED_PATHS` never exempts another's files. `kit-status --check` reads a workspace plan's repo paths only from
  `- owns:` bullets and their continuation lines; a plan with no `owns` line is read whole, as before.
- **Agents** (FB-4): the rendered implementer and test-writer say one git command per Bash call, never chained with
  `&&`, `;` or `|`, in every isolation mode. The gate is unchanged.
- AGENTS.md drops the two workaround lessons these fixes make obsolete ("Template conditions don't stack" and "A plan's
  `verify:` goes straight under its task heading"). The user removes CLAUDE.local.md's "run guard misreads" lesson, as
  that file isn't tracked.

## New test files

All mode 100755, `shellcheck -x -S style` clean, no twelve-digit runs:
- `tests/test-agents-one-git-command.sh`
- `tests/test-enable-hookspath-shadow.sh`
- `tests/test-enable-personal-global-hookspath.sh`
- `tests/test-enable-personal-review-r1.sh`
- `tests/test-enable-personal-review-r2.sh`
- `tests/test-enable-personal-review-s7b-r2.sh`
- `tests/test-hawthorne-dirty-newline-names.sh`
- `tests/test-hawthorne-guard-commit-misreads.sh`
- `tests/test-hawthorne-guard-review-r1.sh`
- `tests/test-hawthorne-guard-review-r2.sh`
- `tests/test-hawthorne-init-unmerged-done.sh`
- `tests/test-hawthorne-overlay-cross-session.sh`
- `tests/test-hawthorne-plan-verifies.sh`
- `tests/test-hawthorne-review-r1.sh`
- `tests/test-hawthorne-ship-base-sha.sh`
- `tests/test-kit-health-companion-fail.sh`
- `tests/test-kit-info-render-stack.sh`
- `tests/test-status-check-workspace-owns.sh`
- `tests/test-verify-audit-rows.sh`
- `tests/test-verify-kit-reserved-ws.sh`
- `tests/test-verify-values-ws-vendored.sh`

## The user's locked edits

With every adapter key at its default, every other 0.6.0 test file passes unchanged (R23). These were the user's own
edits to locked test files, each with its decision:
- **K-5**: `tests/test-kit-health-precommit.sh` (12 assertions; the WARN becomes a FAIL). core-enable-personal D-6 A.
  Patch: `docs/proposals/core-0-6-1-K-5-locked-edit.patch`.
- **K-2**: `tests/test-kit-info.sh` (two lines, so a stacked condition renders). core-0-6-1 D-1 A.
- **K-7**: `tests/test-enable-personal.sh` (one line, for the new note). core-0-6-1 D-2 A.
  K-5, K-2 and K-7 are all in commit 2db3223 on main.
- **K-2b**: `tests/test-pipeline-ship-handoff.sh` line 172, narrowed to a stack on a `HANDOFF_TEMPLATE` line, since the
  ship skill's per-repo lines now stack legitimately. Decided A by the user during this run. It is the user's edit from
  `docs/proposals/core-0-6-1-K-2b-locked-edit.patch`; its commit may land after this branch's code tasks.

## Migration

Every 0.6.0 Hawthorne overlay must be written again with `hawthorne overlay` and approved again (FB-1: without
`"crossSessionInbound": "refuse"`, `lint-overlay`, `approve`, `start` and `resume` refuse it).

## Known limits

- A locked worktree whose directory is gone now FAILs health even with no hooks path (R13 read literally).
- The hook-skip rule reads every quoted string as a possible command, so `echo 'git commit -n is disabled'` is refused
  where 0.6.0 allowed it. This fails closed.
- The gate parks (doesn't allow) any command over 4096 characters, such as a long commit message passed inline; write
  the message to a file and use `git commit -F`.
- If `CLAUDE_PROJECT_DIR` is unset, doesn't hold the run, or doesn't contain the call's cwd, the hooks fall back to
  the call's cwd, as 0.6.0 did; a wrong value that does contain the cwd and holds a run is trusted.
- The run guard refuses, unread, a command of 300 or more lines (a long heredoc or commit message): write it to a
  file. Past 4096 characters it refuses any line holding `commit` and a `-…n…` word, even inside quoted prose. A
  leading `cd "$VAR" && git commit …`, or a `cd` then a newline then a commit, is refused. All fail closed.
- An `exec` whose redirection target holds `$(` or a backtick still reads as ending the hook. This fails closed.
