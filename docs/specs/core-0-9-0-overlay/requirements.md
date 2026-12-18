# core-0-9-0-overlay: the run overlay's guards

Stage S1 of the campaign `docs/specs/core-0-9-0/campaign.md`: C-31, C-33 and C-44 from the roadmap (backlog B-15,
B-17, B-20), with B-71 and B-58 (core-0-9-0 D-3 A). Every task here changes what a run's overlay may hold or how the
run's hooks answer, so every task is +1 review: each fix round gets its own review before the merge.

Decisions: D-1 A (GUARD_HOOK becomes kind `a`, one locked line) and D-2 B (M2 on 2026-12-20), in `decisions.md`.
None open.

## Context

A Hawthorne run works all night with nobody to ask, under an overlay the user approved at prep. The overlay is a list
of allow rules plus the core's fixed settings, and `hawthorne overlay`, `--add`, the lint (at overlay, approve, start
and resume) and the gate hook decide what goes in and what is answered. Five gaps in that, all filed before 0.9.0:

- **C-31 (0.4.0 plan, HAW-28, HAW-30).** A kit can't narrow the lint. Any rule of two or more words may end in `*`, and
  a kit that never wants `-f`, `--force` or `bash -c` in a rule body can only forbid the command run-wide
  (`OVERLAY_FORBIDDEN`), which also stops it as a sandboxed command.
- **C-33 (HAW-31, 0.4.0 plan F-11).** Allow rules can't beat ask rules, so the gate answers the user's ask-rule prompts
  overnight. The dry run shows those rows as `prompt`, but nothing at prep says plainly "these are commands you asked
  to be asked about, and tonight nobody will ask you". A user who wants them refused has no switch. F-11 decided the
  default stays the core's behaviour, with a listing at prep and `refuse` opt-in.
- **C-44 (HOOK P5, HOOK-16).** `GUARD_HOOK` names one guard. A kit with two (its own and another tool's) can't have
  both asked about every rule.
- **B-71.** Since 0.6.2 (G-4) the kit's own guard hooks carry `"onFailure": "block"`, so a guard that can't start,
  crashes or times out blocks the call. A run's overlay doesn't set it on `hawthorne-guard.sh` (0.6.2 Known limits):
  if that hook process can't start, the call goes through, and only the sandbox stands.
- **B-58.** A run's overlay has no rule for `kit-status backlog add`, so a night's lead can't file what it finds but
  doesn't fix. It goes into release notes and evidence instead, and the check-in files it by hand (CLAUDE.local.md,
  core-0-8-0).

The users are kit authors, who set the keys, and the user at prep, who reads the listing and approves the overlay.

## Requirements

### C-31 (B-15): narrowing the lint

- R1. THE core SHALL read `OVERLAY_STAR_PREFIXES`, kind `l`, default empty: rule prefixes, a word list each, after
  which a trailing ` *` may follow.
- R2. WHILE `OVERLAY_STAR_PREFIXES` is empty, THE lint, the dry run, `hawthorne overlay` and `--add` SHALL treat a
  trailing `*` exactly as 0.8.3 does.
- R3. WHEN `OVERLAY_STAR_PREFIXES` holds at least one prefix, and a rule body that isn't one of the core's own rules
  (R7) ends in ` *`, THE core SHALL refuse the rule unless the words before the ` *` equal a listed prefix's words or
  begin with all of them, word for word. Example: the prefix `npm test` lets through `npm test *` and `npm test --ci *`,
  but not `npm tester *` or `npm *`.
- R4. THE core SHALL read `OVERLAY_RULE_REFUSE`, kind `l`, default empty: EREs. Each one refuses any rule body that
  isn't one of the core's own rules (R7) and that it matches (`grep -E`, the whole body, `LC_ALL=C`).
- R5. `OVERLAY_RULE_REFUSE` SHALL apply to rule bodies only. The dry run marks a matching rule REFUSED, `hawthorne
  overlay` leaves it out, `--add` refuses it and the lint refuses an overlay holding it. Nothing else a run does
  changes: a command the pattern matches still runs sandboxed when no rule covers it.
- R6. IF any `OVERLAY_RULE_REFUSE` item isn't a valid ERE THEN THE core SHALL refuse every rule that isn't one of the
  core's own, naming the item, AND `kit-info health` SHALL FAIL it (fail-closed, AGENTS.md).
- R7. THE core's own rules SHALL be exactly the fixed rule bodies `hw_needed` prints (D-5 A): the
  git rules, `<VERIFY_CMD> *`, the `kit-status` rules (B-58's included), the `hawthorne` rules, and the `moab` rules of
  a campaign stage. A rule is the core's by its body alone, so a kit's or a plan's rule with the same body counts as
  the core's. Neither key applies to the core's own rules, which the core's forbidden list governs.
- R8. [PROPERTY] For any settings files, adapter and rule body: a rule that 0.8.3's lint refuses SHALL still be
  refused with `OVERLAY_STAR_PREFIXES` and `OVERLAY_RULE_REFUSE` set to any values (the keys only narrow).

### C-33 (B-17): ask rules overnight

- R9. THE core SHALL read `OVERLAY_ASK_RULES`, kind `s`, default `allow`. The values are `allow` and `refuse`.
- R10. WHEN `hawthorne overlay` writes an overlay in which one or more allow rules came from a dry-run row whose
  outcome was `prompt` because an ask rule matched, THE core SHALL list each such rule with the ask rule and the file
  that holds it. It SHALL say that tonight the gate approves these without asking, and that `OVERLAY_ASK_RULES=refuse`
  refuses them instead. The list comes before "Ask the user", so it's read before approval.
- R11. WHILE `OVERLAY_ASK_RULES` is `allow`, the dry run's stdout, the overlay file, the lint and the gate SHALL behave
  byte for byte as 0.8.3 does, apart from R19, R20 and R22 (D-5 A). Only `hawthorne overlay`'s stdout gains R10's list.
- R12. WHILE `OVERLAY_ASK_RULES` is `refuse`:
  - THE dry run SHALL mark REFUSED, naming the ask rule, each needed rule whose example command an ask rule matches,
    so `hawthorne overlay` leaves it out.
  - `--add` and the lint SHALL refuse a rule body that an ask rule matches, either as its literal words or as those
    words followed by ` x`, as the deny check does.
- R13. WHILE `OVERLAY_ASK_RULES` is `refuse`, THE gate SHALL deny, with its park message, a command that any of the
  user's ask rules matches, even when an overlay allow rule matches it too.
- R14. IF `OVERLAY_ASK_RULES` holds anything other than `allow` or `refuse` THEN THE core SHALL act as `refuse` AND
  `kit-info health` SHALL FAIL it.
- R15. IF the gate can't read the settings files' ask rules WHILE `OVERLAY_ASK_RULES` isn't `allow` THEN it SHALL deny.

### C-44 (B-20): several guards

- R16. `GUARD_HOOK` SHALL become a list of kind `a` (default empty; a kit adds) (D-1 A). A kit that sets it on one line
  SHALL behave exactly as in 0.8.3; a kit that sets it on two lines gets both guards, where 0.8.3 took the last.
- R17. WHEN `GUARD_HOOK` lists more than one guard, THE core SHALL pass a rule only if every listed guard passes it
  (doesn't exit 2). IF any listed guard isn't an executable file THEN every rule SHALL be refused, naming that guard.
- R18. `kit-info health` SHALL FAIL each `GUARD_HOOK` entry that isn't an executable file, naming it.

### B-71: the run guard blocks on failure

- R19. THE overlay writer SHALL set `"onFailure": "block"` on the run guard's hook object (the `PreToolUse` entry for
  `hawthorne-guard.sh`), and on no other hook.
- R20. THE lint SHALL refuse an overlay whose run-guard hook object lacks that field or holds another value. So start
  and resume SHALL refuse an overlay that 0.8.3 wrote until `hawthorne overlay` and `hawthorne approve` run again, and
  MIGRATION.md SHALL say so.
- R21. Before S1's night, the lead SHALL re-probe Claude Code by day, with the user's OK (AGENTS.md: the guard wiring
  changes only after a re-probe). Under a `--settings` overlay, a `PreToolUse` hook with `"onFailure": "block"` whose
  command can't start must block the tool call. The lead records the version and the result in design.md, "Probe".
  IF the call isn't blocked THEN R19 and R20 park, and the rest of S1 goes ahead.

### B-58: a run files backlog entries

- R22. THE core's own rules SHALL include `kit-status backlog add *`, with the example command `kit-status backlog add
  --text-file f` and the reason "file what's found but not done", printed right after `kit-status decision show *`.
- R23. THE core SHALL offer no other `kit-status backlog` rule. An overlay holding only B-58's rule SHALL NOT let the
  gate approve `kit-status backlog set B-1 done x`, `kit-status backlog list`, `kit-status backlog addx` or
  `kit-status backlog-add`.

### Every task

- R24. The locked edits this spec needs are listed exactly in design.md, "Locked edits". The user makes them on S1's
  stage branch before the night, never on main (D-3 A): the overlay fixture for R22, the two kit-info fixtures for R1, R4 and R9, and
  `tests/test-kit-hooks-keys.sh` for R16 (D-1 A). No night commit changes a locked test, a fixture, a render sum or a pinned
  source.
- R25. Each new key SHALL have a default in `lib/adapter.sh`, a row in ADAPTER.md and in MIGRATION.md's "New adapter
  keys", a case in a new `tests/test-*` file, and a value in the web mock that leaves the overlay fixture's output
  unchanged. `GUARD_HOOK`'s change of kind gets a MIGRATION.md "changed" row.
- R26. New cases go in new test files: mode 100755, `shellcheck -x -S style` clean from the repo root, and no run of
  twelve digits. Each guard-side change (R3 to R6, R12, R13, R15, R17, R19, R20) has cases on both sides: what's
  refused, and the nearest neighbour that still passes.
- R27. The spec keeps a `release-notes.md` with the behaviour changes, the new keys and their defaults, the MIGRATION
  lines (R20) and the known limits. S9 writes it into CHANGELOG.md.

## What changes, and what must not

- Changes: `lib/hawthorne/overlay.sh`, `hooks/hawthorne-gate.sh`, `lib/adapter.sh`, `bin/kit-info` (health),
  ADAPTER.md, MIGRATION.md, the web mock's `kit/adapter.conf` (added lines only), and new test files.
- Must not change: `hooks/hawthorne-guard.sh` and `lib/hawthorne/policy.sh` (what a run may never do: nothing here
  loosens it), the kit hooks (`hooks/kit-*.sh`), any `agents/*.md` or `skills/*/SKILL.md` source, and the dry run's
  output with every new key at its default (the locked fixture changes only by B-58's row).

## Out of scope

- The guard holes B-112, B-119, B-120 and B-121 (0.9.1, core-0-9-0 D-2 B), and anything else in `hawthorne-guard.sh`.
- `onFailure` on the gate hook (B-71 names the run guard only: a gate that fails gives no answer, and that's a deny).
- Changing the hawthorne skill's prep text: R10's list is printed by the script, which the skill already tells the
  lead to read with the user.
- C-32 (the approved overlay copy), which is S2.

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved, planned, locked edits in on the stage branch, B-71 probe recorded | 2026-12-18 |
| M2 | S1 merged on main after its reviews | 2026-12-20 |

M1's date is S1's night (core-0-9-0 D-4 B). M2's leaves a day for fix rounds by day (D-2 B), so S2 runs the night of
2026-12-20.
