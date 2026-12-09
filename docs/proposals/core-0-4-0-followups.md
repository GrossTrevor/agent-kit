# core-0-4-0: follow-ups for 0.6.1, from the campaign's lessons

**Backlog:** 1. K-1; 2. K-2; 3. K-3.

Filed at the campaign's close (2026-11-30, the user's choice). Each bug below has a matching lesson in AGENTS.md or
CLAUDE.local.md that tells agents how to work around it; when a fix lands, delete that lesson in the same change.
None blocks anything today. Each one, when picked up, gets a spec or a task with its own new test file (D-1), and item 3
touches a guard, so it also gets a case on both sides in `tests/test-contract.sh` and its own review round (AGENTS.md).

1. **The plan reader gives a task's verify to the wrong task.** `hw_plan_verifies` (`lib/hawthorne/run.sh:301`) sets
   the current task from any heading or bullet whose first four words name a task id, so a `- deps: T2` bullet between
   `### T3` and `- verify:` files T3's verify under T2. Seen on a real run (every verify shifted by one). Fix: take the
   task id only from a heading (or a bullet that starts with the id), or from the nearest `### Tn` above. Lesson:
   AGENTS.md, Hawthorne, "A plan's `verify:` goes straight under its task heading".
2. **Template conditions don't stack.** `cmd_render` (`bin/kit-info:727`) strips one `{{?KEY}}`/`{{!KEY}}` prefix per
   line, so in `{{?A}}{{?B}}` the second prints as text. Three ship-skill lines that need both `WORKSPACE` and in-place
   isolation stay workspace-only because of it. Fix: loop over leading prefixes, keeping the line only if each holds.
   The default renders must stay byte-identical (`tests/fixtures/render-*.sha256`). Lesson: AGENTS.md, Rules for
   changes, "Template conditions don't stack".
3. **The run guard misreads two kinds of commit.** Both fail closed (they refuse what's safe), so a fix narrows a
   guard and needs the review round above.
   - `hw_touches_base` (`lib/hawthorne/policy.sh:172`) compares the branch name in whatever repo the commit runs in,
     so a commit in a scratch repo under `TMPDIR` whose branch is named like the base is refused as changing the base.
     Fix: compare only when that repo is one of the run's repos (same common git dir).
   - The hook-skipping rule (`lib/hawthorne/policy.sh:62`) matches a short `-…n…` option anywhere after `commit`,
     quoted message text included, so a message with the word "enable" followed by "-n" is refused. Fix: skip quoted
     text when looking for the option, as `hw_simple_command` already tracks quotes.
   Lesson: CLAUDE.local.md, the run guard's misread commits.

Also decided for 0.6.1, already in `docs/specs/core-enable-personal/decisions.md`: D-5 A (a guarded line for a global or
system hooks path, S7B-9) and D-6 A (the user's edit of 12 locked assertions, then the companion FAIL, S7B-5, D-4 A).

Sources: `.agent/moab/archive/core-0-4-0/lessons-proposal.md` (the S1, S2b and S4 lessons), the code on main at
0.6.0 (a42def9), read at the close.
