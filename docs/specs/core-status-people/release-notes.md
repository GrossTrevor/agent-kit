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

Known limits (0.5.0):

- The floor reads a deferral only as a parenthesised option, or one whose text starts "defer" (in any case, bullets and
  markdown aside). `C. Wait` and `C. Leave it open` are not read as the deferral. Write it `(C. defer — …)`.
- The floor reads the option as one letter (`B`, `Option B`, `(B)`), the confidence as exactly `high` or `medium`, and
  every `[ask: <who>]` tag in the header, in any case. Anything else it can't read, it refuses.
- The `Confidence:` key counts only after a line start, whitespace, or one of `*`, `(`, `[`, `>` (with one `_` after
  it). `Over-confidence:` and `Self-confidence:` are not the field, but the floor still reads their value and refuses a
  low one. A space-like character other than ASCII whitespace after the colon (an EM SPACE, say) is not read as
  space, so the value is missing and the brief is refused.
- The floor reads the confidence only on the Recommendation line and the line after it, not further down.
- Where the Confidence field starts is a short list of boundaries. `[Confidence: medium]` and `smaller.Confidence: high`
  are refused: the floor can't tell them from the field, so it fails closed.
- A deferral written in inline code or quotes (`` `Defer` ``, `"Defer"`) is not read as the deferral. Write it plainly.
- An `[ask:]` tag spelled with a lookalike non-ASCII letter (a KELVIN SIGN K, say) is routed by the status views but not
  refused by the floor.
- The digits in `USER_LABEL` depend on the locale: health can pass `P²` under a UTF-8 locale.
- The session-start line and `/decide` don't yet route an `[ask: <who>]` entry to the person it names.
- `Confidence: high — the tests pin it.` is refused. End the value with a period: `Confidence: high.`.
- A reason that mentions another option is decided: `A because B needs a migration`, `plan B`, `C-19` and `B-tree` all
  leave the recommendation as A (or B, C). Only a second choice joined to the leading letter is refused (`A or B`,
  `A/B`, `A and B`, `Option A or Option B`, `A, B`, `A & C`). One written in markdown, such as `**A** or **B**`, is
  not caught: it is decided as A.
- With `CHECK_WORKSPACE_REPOS=on`, a repo counts as touched when the plan names a path that starts with the repo's path
  (`src/app/`, not `src/web/src/app/`). A sentence in the plan's prose that names a repo's path counts too.
