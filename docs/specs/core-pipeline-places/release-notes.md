# core-pipeline-places: release notes

CHANGELOG lines for 0.5.0.

- New adapter key `AGENT_ISOLATION` (C-6; 0.5.0; default `worktree`, which renders every agent and skill as 0.4.0
  does): `worktree`, `none` or `caller`. `none` runs each task in place, in the main checkout of each repo, one at a
  time; `caller` asks a new optional adapter.sh function, `kit_isolation <root>`, through the new `kit-info isolation
  [<dir>]`, which prints `worktree` or `none` for the place. With no `kit_isolation`, `caller` prints `worktree`.
- New adapter key `SPECS_TRACKED` (C-7; 0.5.0; default `yes`, as 0.4.0): `no` makes specs personal. /ship reads them
  from the main checkout's `SPECS_DIR` and never commits them, and the new `kit-info specs-ignored [<dir>]` checks
  that git ignores them in every repo.
- New adapter key `HANDOFF_TEMPLATE` (C-8; 0.5.0; default empty, and /ship's hand-off is 0.4.0's): a file of hand-off
  steps in the morning-actions syntax, printed by the new `kit-status handoff <slug>` in place of the built-in push and
  browser steps. Text for the human; nothing runs it.
- Templates test the new keys through four derived names, `AGENT_IN_WORKTREE`, `AGENT_IN_PLACE`, `AGENT_BY_PLACE` and
  `SPECS_UNTRACKED`, which `kit-info render` knows and which aren't adapter keys.
- `kit-info specs-ignored` walks `SPECS_DIR` a component at a time (R27, R28, R29, R30): every `link` on the way
  inside the repo gets its own exclude line, beside the end's, so print and append every line; a `.gitignore` inside
  `SPECS_DIR` no longer counts as the directory being ignored; each line is asked about as a literal pathspec
  (`GIT_LITERAL_PATHSPECS` is refused by `git check-ignore`, so the path gets a `./` in front), so a name such as
  `:specs` is no pathspec magic; and the in-place check before an implementer starts asks for the
  `test(<id>)` commit only when the test-writer just ran, so a task whose tests are already committed, and a resumed
  task, pass when they are committed at HEAD.

## Known limits

What the night found and decided to leave.

- Finding 5: a `[` or `\` glob character in `SPECS_DIR` (`docs/sp[e]cs`) and a `SPECS_DIR` inside a submodule stay
  "not ignored" after the step. It fails closed: `kit-info specs-ignored` exits 1 and the user checks that repo by
  hand. A `*` or `?` is different: the check passes, and the printed line also hides sibling paths it matches
  (`docs/spacs/`). Escape them in the exclude file by hand.
- From S5's guard round on these fixes (docs/proposals/core-pipeline-places-review-s5-t11.md), each as open before that round's fixes (S4's code):
  - a chain of links (`docs/specs` to `../bridge`, which links to `private/specs`) gives the middle link no exclude
    line, so git still shows `bridge` after the step;
  - a newline in a directory or link target name splits or drops a printed line, and the check can pass while git
    shows spec files;
  - a `SPECS_DIR` that is a regular file passes the check while git shows it.

- `kit-info render` can't stack conditions, so the three /ship SKILL lines that need a workspace and in-place together
  stay in the workspace `none` render.
- For the same reason, the `none` render keeps three worktree reasons that need specs and isolation together. The
  actions stay right; the reasons don't hold in place: /ship's step 1 ("agent worktrees are made from commits"), its
  step 3 ("Before any worktree starts") and /hawthorne prep's step 2 ("worktrees only see commits").
- D-8 A: in a workspace with `HANDOFF_TEMPLATE` set, the "repeat the push" sentence stays, followed by the line naming
  `kit-status handoff`.
- D-9 A: an empty `note:` line in a hand-off template behaves as in 0.4.0.
- D-6 A: in a workspace, a repo's own `.agent/allow-test-edits` covers in-place edits only; the workspace root's covers
  both.
- D-7 A: an in-place retry builds on the failed attempt's commits.
