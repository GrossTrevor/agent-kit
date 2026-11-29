# release-0-6-0: design

As release-0-5-0's design, with these differences:
- **No code.** This release adds no key, function or behaviour of its own. Its tasks write the release files and run
  the two tools.
- **The vendored-copy check first (R8)**, one plain command at a time, as release-0-5-0's: `grep -l 'docs/specs/'
  tests/*.sh`, `cp -R` the core to `.agent/tmp/vendored-check/` without `docs/specs/`, then `bash` each candidate there.
  core-hawthorne-fold R18 and core-enable-personal R12 ask their new tests to skip without `docs/specs/`.
- **The wording.** core-hawthorne-fold brief 1 decides whether the raw-rebase refusal "applies to every kit" or comes
  with the fold. core-enable-personal brief 1 decides whether the "Tests:" bullet names the `ADDED_060` edit.
- **The tarball last (R9).** The plan orders release-check and make-release after the release's own review and any fix
  round, so the tarball is built once, from the final commit.

## CHANGELOG.md
`## 0.6.0 (<date -u +%F>)` above `## 0.5.0 (…)`: the paragraph of R4, then one bold-led bullet per behaviour change,
grouped as:
- piece f (C-9), with the raw-rebase refusal first and marked as a tightening, then the fold, marked opt-in;
- piece g (C-13);
- the "Tests:" bullet.

## MIGRATION.md
`## 0.5.0 to 0.6.0`, after `## 0.4.0 to 0.5.0`, holding:
- the sync step;
- "New keys" and "New commands", as lists, from a diff of `KA_KEYS` and `KA_FUNCTIONS` against
  `git show <0.5.0's release commit>:lib/adapter.sh`;
- "What a kit does to use them";
- "What behaves differently".

## Authorization, state machine, formal model
As release-0-5-0: the user owns syncs, tags and pushes. No states. No model.

## Failure modes
| failure | effect |
|---|---|
| a locked test reads `docs/specs/` | R8 finds it before release-check, and it becomes a brief, not a failed night |
| release-check fails | T3 fails with the log's tail, no tarball, and the stage is NOT READY |
| a fix lands after the tarball | named in the journal and the evidence; the user rebuilds it (make-release won't overwrite without `--force`) |
