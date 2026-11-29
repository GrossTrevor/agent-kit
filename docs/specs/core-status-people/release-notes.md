# core-status-people: release notes

CHANGELOG lines for 0.5.0.

- New adapter key `USER_LABEL` (C-11; 0.5.0; default `user`): the name `kit-status decision answer` writes for the
  person who answered. It is written into the spec's tracked `decisions.md`, so pick a name you are happy to publish.
  `kit-info health` FAILs a value outside `^[A-Za-z][A-Za-z0-9._-]{0,31}$`.
- New adapter key `CHECK_WORKSPACE_REPOS` (C-12; 0.5.0; default `off`, as 0.4.0): `on` makes `kit-status --check` run
  its git checks in each repo of a multi-repo workspace. `kit-info health` FAILs anything but `off` or `on`.
- The decide floor (C-19; 0.5.0): `hawthorne decide` is a tightening for every kit, with no key to turn it off. It
  refuses an answer unless the brief's confidence is high or medium, the answer is the brief's own recommendation,
  it is never the deferral, and the header carries no `[ask: <who>]` naming someone else. It checks the brief file
  and, for a brief already logged, the logged entry too; a refusal exits 3 and changes nothing.
- The `[ask: <who>]` tag (C-19; 0.5.0): a decision header may carry `[ask: <who>]`. `kit-status` leaves it out of the
  question text, and an open entry that names someone other than the user (or `USER_LABEL`) is not counted as
  "waiting on you"; the outputs say `get D-<n> answered by <who>` instead.
- `kit-status decision add` now accepts `Confidence: High` (and `Medium`, `Low`) in any case; the `Confidence:` line
  is still required.
