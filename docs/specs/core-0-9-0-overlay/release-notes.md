# core-0-9-0-overlay: release notes

The CHANGELOG lines and MIGRATION text for release 0.9.0 (S9, which owns CHANGELOG.md, VERSION, README.md and
MIGRATION.md), the test files and the known limits. Built from requirements.md (R1-R27), plan.md's "Needs attention" and
the code on the stage branch. It closes C-31 (B-15), C-33 (B-17), C-44 (B-20), B-71 and B-58.

## CHANGELOG lines

What a run's overlay may hold is narrower where a kit asks for it, and the run guard fails closed. With the new keys
unset, two things differ from 0.8.3: an overlay 0.8.3 wrote must be written and approved again, and a run may file
backlog entries.

**Changed: the run guard blocks on failure (B-71; R19, R20)**
- The overlay sets `"onFailure": "block"` on `hawthorne-guard.sh`'s hook object, and on no other hook. A run guard that
  can't start, crashes or times out now blocks the call; before, the call went through and only the sandbox stood.
  Checked on Claude Code 2.1.352 with a hook whose command doesn't exist: the call was blocked, and without the field
  it ran (design.md, Probe).
- The lint refuses an overlay without the field, with another value, or with it on another hook, so `hawthorne approve`,
  `start` and `resume` refuse an overlay that 0.8.3 wrote. Run `hawthorne overlay` and `hawthorne approve` again.

**New: two adapter keys that narrow what an overlay may hold (C-31; R1 to R8)**
- `OVERLAY_STAR_PREFIXES` (list, default empty): command prefixes, matched word for word. Once it holds one, a rule may
  end in ` *` only after one of them: `npm test` lets through `npm test *` and `npm test --ci *`, not `npm tester *`.
- `OVERLAY_RULE_REFUSE` (list, default empty): EREs. A rule whose body matches one is refused. It applies to rules
  only: a matching command still runs sandboxed when no rule covers it.
- Both apply at the dry run (REFUSED, left out of the overlay), at `--add` and in the lint. Neither applies to the
  core's own rules (git, the verify command, `kit-status`, `hawthorne`, and `moab` in a campaign), so a kit can't stop a
  run from committing. They only narrow: nothing 0.8.3 refused passes.
- A bad ERE refuses every rule but the core's, and `kit-info health` FAILs it.

**New: ask rules at prep, and `OVERLAY_ASK_RULES` (C-33; R9 to R15)**
- `hawthorne overlay` now lists each allow rule that one of the user's ask rules covers, with the ask rule and its file,
  and says that tonight the gate approves them without asking. This is the only output that changes under the default.
- `OVERLAY_ASK_RULES` (default `allow`, which is 0.8.3's behaviour) can be set to `refuse`. Then the dry run, `--add`
  and the lint refuse a rule an ask rule covers, and the gate denies a command an ask rule matches even when an allow
  rule covers it.
- `refuse` covers the core's own rules too. If your ask rules cover `git commit *`, every commit rule is REFUSED, and
  every task parks at its first commit. Narrow the ask rule or keep `allow`.
- Any other value, an empty one included, is read as `refuse`, and health FAILs it.
- Under `refuse` the gate denies when it can't list the settings files, can't read one that exists, or can't extract
  the ask rules of one that is valid JSON. A file that isn't valid JSON is skipped, as Claude Code ignores it.

**Changed: `GUARD_HOOK` is a list (C-44; R16 to R18)**
- A kit with several guards gives one `GUARD_HOOK` line each. A run's overlay passes only a rule that every guard
  passes. One guard that can't be run refuses every rule, and health FAILs each bad entry by name. 0.8.3 used the last
  line only; a kit with one line behaves as before.
- `kit-info --json` shows `GUARD_HOOK` as an array (`[]`, or `["<path>"]`), where 0.8.3 gave a string. `kit-info get`
  and the table read as before for one line.

**New: a run can file backlog entries (B-58; R22, R23)**
- The core's own rules gain `kit-status backlog add *`. No other `kit-status backlog` command gets a rule.

## New keys

| key | kind | default |
|---|---|---|
| `OVERLAY_STAR_PREFIXES` | list, replaces the default (`l`) | empty |
| `OVERLAY_RULE_REFUSE` | list, replaces the default (`l`) | empty |
| `OVERLAY_ASK_RULES` | scalar (`s`) | `allow` |
| `GUARD_HOOK` | changed: scalar to a list a kit adds to (`a`) | empty, as before |

## MIGRATION text

Already in MIGRATION.md: the three keys' rows and the `GUARD_HOOK` changed-kind row under "New adapter keys", and a
`## 0.8.3 to 0.9.0` section with the re-approval line (R20). S9 completes that section, removes its last line ("Stage S9
completes this section.") and adds:

- A script that reads `GUARD_HOOK` from `kit-info --json` must take an array.
- A kit that set `GUARD_HOOK` on two lines got only the last one; now both are asked about every rule.

## Test files

From `git diff --name-only main HEAD -- tests/`. New:
- `tests/test-hawthorne-ask-rules.sh`
- `tests/test-hawthorne-ask-rules-unreadable.sh`
- `tests/test-hawthorne-guard-hooks.sh`
- `tests/test-hawthorne-overlay-narrowing.sh`
- `tests/test-hawthorne-overlay-onfailure.sh`
- `tests/test-kit-info-overlay-keys-0-9-0.sh`

Added lines only: `tests/mocks/web/kit/adapter.conf` (five lines, D-4 A).

The user's locked edits, named separately:
- 40405c9 (D-1 A, D-3 A): `tests/fixtures/hawthorne-overlay-0.5.0.txt`, `tests/fixtures/kit-info-defaults.tsv`,
  `tests/fixtures/kit-info-full.tsv` and `tests/test-kit-hooks-keys.sh`.
- 1471448 (D-6 A): `tests/test-contract-fold.sh`.

Check this list against the diff again after any fix round.

## Known limits

- The list of ask-covered rules (R10) comes from the dry run. A rule added with `--add` that an ask rule covers isn't
  in it, though under `allow` the gate approves it just the same.
- The lint's message for an overlay 0.8.3 wrote is "the overlay holds more than allow rules and the kit's own settings:"
  with nothing after it: it prints extra lines only, never a missing one. MIGRATION.md says what to do.
- Only the gate checks for a settings file it can't read, or whose ask rules it can't extract. At the dry run, `--add`
  and the lint such a file's rules, deny rules included, are missed, as in 0.8.3.
- An `OVERLAY_STAR_PREFIXES` item that holds a `*` matches nothing, and health doesn't say so.
- The gate hook has no `onFailure`: a gate that fails gives no answer, which in a run is a denial.
- The lint checks the core's rule list once per rule rather than once per command. The result is the same; the cost
  grows with the overlay (B-166).
- The guard holes B-112, B-119, B-120 and B-121 are unchanged (0.9.1).
