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
  is still required. It also accepts the bold key, `**Confidence:** high`.

Known limits (0.5.0):

- The floor reads a deferral only as a parenthesised option, or one whose text starts "defer" (in any case, bullets and
  markdown aside). `C. Wait` and `C. Leave it open` are not read as the deferral. Write it `(C. defer — …)`.
- The floor reads the option as one letter (`B`, `Option B`, `(B)`), the confidence as exactly `high` or `medium`, and
  every `[ask: <who>]` tag in the header, in any case. An Option field or confidence it can't read, it refuses. A
  Recommendation is refused for the second-choice forms listed below, when the floor can't read a leading letter
  (`either A or B works`, `"A" or "B"`), or when two Recommendation lines disagree; other text after the letter is a
  reason.
- The `Confidence:` key counts only after a line start, whitespace, or one of `*`, `(`, `[`, `>` (with one `_` after
  it). `Over-confidence:` and `Self-confidence:` are not the field, but the floor still reads their value and refuses a
  low one. A space-like character other than ASCII whitespace after the colon (an EM SPACE, say) is not read as
  space, so the floor reads the value as the EM SPACE plus `high`, which isn't `high`, and the brief is refused.
- The floor reads the confidence only on the Recommendation line and the line after it, not further down.
- Where the Confidence field starts is a short list of boundaries. `[Confidence: medium]` is the field, but it is
  refused because its value reads `medium]`; `[Confidence: medium.]` is decided (the period rule below).
  `smaller.Confidence: high` is not read as the field, so the confidence is missing and the brief is refused.
- A deferral written in inline code or quotes (`` `Defer` ``, `"Defer"`) is not read as the deferral. Write it plainly.
- An `[ask:]` tag spelled with a lookalike non-ASCII letter (a KELVIN SIGN K, say) is routed by the status views but not
  refused by the floor.
- The digits in `USER_LABEL` depend on the locale: health can pass `P²` under a UTF-8 locale.
- The session-start line and `/decide` don't yet route an `[ask: <who>]` entry to the person it names.
- `Confidence: high — the tests pin it.` is refused. End the value with a period: `Confidence: high.`.
- A reason that mentions another option is decided: `A because B needs a migration`, `plan B` and `B-tree` all leave
  the recommendation as A (or B, C), and so does `A because C-19's floor …`. Only a second option letter of the brief,
  joined to the leading one by `or` or `and` (in any case), `/`, `+`, `&`, `,`, `;` or `|`, is refused (`A or B`,
  `A/B`, `A OR B`, `Option A or Option B`, `A or OPTION B`, `A, B`, `A & C`), with markdown, quotes or spaces around
  either letter (`**A** or **B**`). Every capital in a run joined by those separators is checked, so `A or X or B` and
  `A, I or B` are refused; a capital that isn't one of the brief's options (`A, I think, …`) is not a second choice
  unless another joined capital follows it. `A or A` is not a second choice. A capital followed by a digit counts as
  a letter, so `A or B2` is refused, and `A, C-19 says so` is refused too: the floor can't tell it from a second
  choice, so it fails closed. Write `A because C-19 says so`. A digit inside a joined run doesn't end the check, so
  `A or X2 or B` and `A, 2, B` are refused as well. A capital right after a digit or a space, without a separator
  (`A or X2B`, `A or X B`), isn't joined, so that brief is decided as A.
- `or` or `and` with a letter glued on still reads as a separator, so `A orB`, `A, 2 orB` and `A, 2andB` are refused
  (it fails closed). Put a space after the word.
- A separator broken by an invisible character (a zero width space inside `or`, say) is not read as one, so that brief
  is decided as A, like the lookalike-letter line above.
- A second option joined by any other word (`A vs B`, `A then B`, `A, or perhaps B`) is decided as A. Write one letter,
  then `because`.
- A Recommendation line of 100 KB or more takes seconds to check (about 10 s at 100 KB). A timeout leaves the brief unanswered, though it may already be filed as an open entry.
- With `CHECK_WORKSPACE_REPOS=on`, a repo counts as touched when the plan names a path that starts with the repo's path
  (`src/app/`, not `src/web/src/app/`). A sentence in the plan's prose that names a repo's path counts too.
