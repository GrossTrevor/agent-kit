# core-enable-personal: release notes

CHANGELOG lines for 0.6.0.

- New adapter key `ENABLE_CORE_FILES` (C-13; 0.6.0; default `on`, as 0.5.0): with `off`, `kit-enable` skips the core's
  own AGENTS.md and CLAUDE.md and the note on CLAUDE.md importing AGENTS.md, for repos a team owns. A kit's items are
  written as before. `kit-info health` FAILs anything but `on` or `off`.
- New adapter key `ENABLE_PRECOMMIT` (C-13, F-5; 0.6.0; default `hookspath`, as 0.5.0): with `gitdir`, `kit-enable`
  writes the core's pre-commit hook into each repo's git directory and changes nothing in the worktree or the git
  config. An existing hook is never moved or overwritten: the core's hook goes beside it, with a step that adds one
  line to it. `kit-info health` FAILs anything but `hookspath` or `gitdir`, and, with `gitdir`, FAILs `pre-commit` for
  each repo whose hook neither is the core's nor runs it.
- New adapter key `PROJECT_NOTES_FILE` (C-13; 0.6.0; default `AGENTS.md`): the file /onboard writes project facts into,
  and the derived name `NOTES_IN_AGENTS` (set when it is `AGENTS.md`) for templates. `kit-info health` FAILs an empty
  value, an absolute path or one with a `..` segment.
- Staging (C-13; 0.6.0): `kit-enable` no longer stages a path it created that git ignores; it lists it as "created
  (not staged: ignored)" and stages the rest.

- The notes file in the templates (C-13; 0.6.0): `/onboard`, `/spec` and the implementer name `PROJECT_NOTES_FILE` where
  they named AGENTS.md as the facts file. With `PROJECT_NOTES_FILE` not `AGENTS.md`, /onboard also drops its step that
  makes CLAUDE.md import `@AGENTS.md`. With the default, every render is byte-identical to 0.5.0.

Known limits:
- (core-enable-personal D-2 A) With `ENABLE_PRECOMMIT=gitdir`, a repo whose hook is an older core render FAILs
  `kit-info health` after a sync that changes the hook template, until the user deletes the core's hook and re-runs
  enable (ADAPTER.md gives the steps). Enable never overwrites a hook.
- (S7B-4) "Holds R6's line" is a whole-line match with no unconditional `exit` line before it. R6's line inside a quoted
  heredoc or a conditional still passes health and enable, though the shell never runs it. A full parse isn't worth it.
- (S7B-5, core-enable-personal D-4 A and D-6, open) `kit-info health` reports a companion `<KIT_NAME>-pre-commit` that is
  missing, not executable or not the current render as a WARN, not the FAIL D-4 A asked for: the locked
  `tests/test-kit-health-precommit.sh` asserts the WARN, and only the user can edit it. Every commit in that repo still
  fails until the companion is fixed. It lands once D-6 is decided.
- (S7B-9, core-enable-personal D-5, open) When `core.hooksPath` comes from the global or system git config, the effective
  hook is one every repo on the machine runs, and enable gives the same step (add R6's line there). Following it makes
  commits in repos without the kit fail, as `<KIT_NAME>-pre-commit` isn't found. It fails closed; the user decides D-5.
- With the default `hookspath`, enable sets `core.hooksPath` even when `.git/hooks/pre-commit` exists, so that hook stops
  running without a word. This is 0.5.0's behaviour, kept (R5); a candidate for a later release.

Tests: the user's approved edit to three locked tests (core-enable-personal D-1 A) adds `PROJECT_NOTES_FILE` and
`NOTES_IN_AGENTS` to their forward-only lists as `ADDED_060`.
