# release-0-5-0: design

As release-0-4-0's design §2 and §3, with three differences:
- **No code.** This release adds no key, function or behaviour of its own. Its tasks write the release files and run
  the two tools.
- **The vendored-copy check first (R8).** One plain command at a time, as a run's gate needs:
  1. `grep -l 'docs/specs/' tests/*.sh` lists the candidates.
  2. `cp -R` the core to `.agent/tmp/vendored-check/` with `docs/specs/` left out.
  3. Run each candidate there with `bash`.

  Every test file on the branch's HEAD is locked, those S4 and S5 added included (AGENTS.md, "Kit hooks"), so any
  failure is a brief for the user's edit, and T2 waits on it. core-pipeline-places R24 and core-status-people R18 ask
  their new tests to skip without `docs/specs/`, so none is expected.
- **C-19's wording.** core-status-people brief 1 decides whether the CHANGELOG says "applies to every kit" or names the
  opt-out key.

## CHANGELOG.md
`## 0.5.0 (<date -u +%F>)` above `## 0.4.0 (…)`: the paragraph of R4, then one bold-led bullet per behaviour change,
grouped as:
- pieces d (C-6, C-7, C-8);
- piece e (C-11, C-12, C-19), with C-19 first and marked as a tightening;
- the "Tests:" bullet.

## MIGRATION.md
`## 0.4.0 to 0.5.0`, after `## 0.3.2 to 0.4.0`, holding:
- the sync step;
- "New keys" and "New functions, commands and tags", as lists, from a diff of `KA_KEYS` and `KA_FUNCTIONS` against
  `git show <0.4.0's release commit>:lib/adapter.sh`;
- "What a kit does to use them";
- "What behaves differently".

## Authorization, state machine, formal model
As release-0-4-0: the user owns syncs, tags and pushes. No states. No model.

## Failure modes
| failure | effect |
|---|---|
| a locked test reads `docs/specs/` | R8 finds it before release-check, and it becomes a brief, not a failed night |
| release-check fails | T3 fails with the log's tail, no tarball, and the stage is NOT READY |
