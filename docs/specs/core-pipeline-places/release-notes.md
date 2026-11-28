# core-pipeline-places: release notes

CHANGELOG lines for 0.5.0.

- New adapter key `AGENT_ISOLATION` (C-6; default `worktree`, which renders every agent and skill as 0.4.0 does):
  `worktree`, `none` or `caller`. `none` runs each task in place, in the main checkout of each repo, one at a time;
  `caller` asks a new optional adapter.sh function, `kit_isolation <root>`, through the new `kit-info isolation
  [<dir>]`, which prints `worktree` or `none` for the place.
- New adapter key `SPECS_TRACKED` (C-7; default `yes`, as 0.4.0): `no` makes specs personal. /ship reads them from the
  main checkout's `SPECS_DIR` and never commits them, and the new `kit-info specs-ignored [<dir>]` checks that git
  ignores them in every repo.
- New adapter key `HANDOFF_TEMPLATE` (C-8; default empty, and /ship's hand-off is 0.4.0's): a file of hand-off steps
  in the morning-actions syntax, printed by the new `kit-status handoff <slug>` in place of the built-in push and
  browser steps. Text for the human; nothing runs it.
- Templates test the new keys through four derived names, `AGENT_IN_WORKTREE`, `AGENT_IN_PLACE`, `AGENT_BY_PLACE` and
  `SPECS_UNTRACKED`, which `kit-info render` knows and which aren't adapter keys.
