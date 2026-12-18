# core-0-9-0-overlay: design

## Components

Everything lives in the core. No kit file changes, apart from the web mock's added lines (R25).

| file | what changes | requirements |
|---|---|---|
| `lib/adapter.sh` | three new `KA_KEYS` rows, right after `OVERLAY_FORBIDDEN_SUMMARY`, in this order: `OVERLAY_STAR_PREFIXES` (`l`, empty), `OVERLAY_RULE_REFUSE` (`l`, empty), `OVERLAY_ASK_RULES` (`s`, `allow`). `GUARD_HOOK`'s kind goes from `s` to `a` (D-1 A). | R1, R4, R9, R16 |
| `lib/hawthorne/overlay.sh` | the core's own rules as their own function; both narrowing keys in `hw_rule_problem`; the ask-rule check; the ask-rule list in `cmd_overlay`; the guard list in `hw_guard_passes`, `hw_guard_clear_all` and `hw_rule_problem`; `onFailure` in `hw_overlay_json`; B-58's row | R2 to R8, R10 to R12, R14, R17, R19, R20, R22, R23 |
| `hooks/hawthorne-gate.sh` | under `refuse`, deny a command an ask rule matches | R13, R15 |
| `bin/kit-info` | `cmd_health`: FAIL a bad ERE, a bad `OVERLAY_ASK_RULES` value, and each `GUARD_HOOK` entry that isn't an executable file | R6, R14, R18 |
| `ADAPTER.md`, `MIGRATION.md` | key rows, the `GUARD_HOOK` change, and the re-approval line for 0.8.3 overlays | R20, R25 |
| `tests/mocks/web/kit/adapter.conf` | five added lines (D-4 A): `OVERLAY_STAR_PREFIXES=git`, `OVERLAY_STAR_PREFIXES=mock-metrics log` and `OVERLAY_STAR_PREFIXES=npm test` (`git` because the locked `tests/test-contract-fold.sh:265` expects `overlay --add 'git log -p *'` written on both mocks; `npm test` because `tests/test-contract.sh:107` expects the mock's `npm test *` candidate sandboxed), `OVERLAY_ASK_RULES=allow`, and one `OVERLAY_RULE_REFUSE` line holding the ERE for a `-f` or `--force` word. Every locked test's overlay output stays as it is | R25 |

Nothing changes in `hooks/hawthorne-guard.sh`, `lib/hawthorne/policy.sh`, the kit hooks, or any pinned source.

### The core's own rules (R7)

`hw_needed` begins with a fixed `printf` of the git, verify and `kit-status` rules, then the kit's candidates, then the
fixed `hawthorne` rows, the fold row when it's on, and the campaign's `moab` rows. Lift each fixed group into a
function, and keep `hw_needed` printing them where it prints them now. The groups are rule body, example and reason,
tab-separated, and the kit's candidates stay between the git and `hawthorne` groups. `hw_is_core_rule <body>` is then
an exact match against the first column of every group. The fold row counts only while `RUN_FOLD_FIXUPS` is on, and
the `moab` rows only for a run file with a campaign, as now. That way, R2 and R11's byte-for-byte promise holds:
`hw_needed`'s output doesn't change except for B-58's row.

### Narrowing (R3 to R6)

In `hw_rule_problem`, after the shell-syntax and URL checks and before the forbidden-list check, for a body that isn't
the core's:
- **The star rule (R3):** if the key has items and the body ends in ` *`, split the literal (without ` *`) and each
  prefix into words with `read -ra`. The literal passes when its first N words equal a prefix's N words. Otherwise:
  "a trailing * may follow only <the prefixes>, by the kit's OVERLAY_STAR_PREFIXES".
- **The refuse rule (R4, R6):** for each item, `LC_ALL=C grep -qE -- "$item" <<<"$body"`. Exit 0 refuses ("the kit
  refuses this as a rule: OVERLAY_RULE_REFUSE <item>"). Exit 2 means a bad ERE, which refuses ("OVERLAY_RULE_REFUSE
  item <item> isn't a valid ERE, so no rule outside the core's own can be checked"). Capture the exit status
  explicitly. Under `pipefail` a `| grep -q` can fail on SIGPIPE (AGENTS.md, Traps), so feed the body as a here-string.

Neither check runs for the core's own rules, so a kit can't stop a run from committing.

### Ask rules (R10 to R15)

- **Where the list comes from (R10).** `dry-run.tsv` already records each row's outcome and the rule it matched. A row
  whose outcome is `prompt` and whose rule column doesn't start with `excludedCommands` was matched by an ask rule.
  `cmd_overlay` prints those rows after the allow list, under "Your ask rules cover these. Tonight the gate approves
  them without asking you", one line each: the rule body, then the ask rule and file as the tsv holds them. Then it
  adds "To refuse them instead, set OVERLAY_ASK_RULES=refuse in the kit's adapter and run the dry run again." With no
  such rows it prints nothing new.
- **`refuse` at the dry run, `--add` and the lint (R12).** `hw_rule_problem` gets one more check, after the deny check
  and only while the key isn't `allow`: `hw_match ask "$lit"` or `hw_match ask "$lit x"`. That covers `--add` and the
  lint. The dry run calls `hw_rule_problem` on the body, and also classifies the example command. When the key isn't
  `allow` and `hw_classify` says `prompt` from an ask rule, the dry run writes REFUSED, "an ask rule covers it, and
  OVERLAY_ASK_RULES is refuse: <rule> [<file>]".
- **The gate (R13, R15).** When `ka_get OVERLAY_ASK_RULES` isn't `allow`, the gate reads the ask rules from the same
  files the overlay was built from: `hw_settings_candidates` and `hw_settings_files`, which it gets by sourcing
  `lib/hawthorne/overlay.sh` with `MAIN` set to the run's checkout. Then each ask rule is matched against the command,
  both as typed and after the `cd` split (R13; corrected after review r1, findings 1 and 4: the gate matches the rules
  its own checked read printed). A match denies with the park message. A failure to read them denies. This runs
  only under `refuse`, so the default gate does no more work than now. It stays inside the gate's 7-second deadline:
  a few `jq` calls.
- **A bad value (R14).** Anything but `allow` counts as `refuse` wherever the key is read. Health says FAIL, "is not
  allow or refuse".

### Several guards (R16 to R18)

`HW_GUARD_HOOK` becomes an array (`mapfile` from `ka_get GUARD_HOOK`, blank lines dropped).
- `hw_guard_passes` asks each guard in turn and passes only when none exits 2.
- `hw_guard_clear_all` asks each guard with the whole list. `HW_GUARD_CLEARED` is set only when every guard clears it.
- `hw_rule_problem` refuses when any entry isn't executable, naming it.
- `kit-info health` loops over the entries, one FAIL line each.

A kit with one line naming an executable file gets a list of one, which is 0.8.3's path (R16). A directory, or a key
that can't be read, refuses every rule, where 0.8.3 passed every rule (reviews r1 and r2).

### The run guard blocks on failure (R19, R20)

`hw_overlay_json` adds `onFailure: "block"` to the guard's hook object:
`PreToolUse: [{matcher: …, hooks: [{type: "command", command: $guard, onFailure: "block"}]}]`. The lint already
requires everything but the allow rules to equal what the writer produces, so R20 needs no new lint code. Every 0.8.3
overlay then fails the lint with the existing "holds more than allow rules" message, which the MIGRATION line
explains.

### B-58 (R22, R23)

One more row in `hw_core_rules`, after `kit-status decision show *`:
`kit-status backlog add *`, `kit-status backlog add --text-file f`, `file what's found but not done`.
`hw_rule_matches` already matches at a word boundary (`policy.sh:1121-1122`), so `backlog addx` and `backlog-add`
don't match. The gate's single-command check refuses anything chained after it.

## State machine

There's no new state. One existing transition changes: an approved run whose overlay 0.8.3 wrote moves from
"startable" to "refused at start and resume" until it's rewritten and approved again (R20).

## Failure modes

| failure | what happens |
|---|---|
| a bad ERE in `OVERLAY_RULE_REFUSE` | every rule but the core's is refused, and health FAILs (R6). The run can still commit and verify. |
| a bad `OVERLAY_ASK_RULES` | read as `refuse`, and health FAILs (R14) |
| the gate can't read the settings under `refuse` | deny (R15) |
| one `GUARD_HOOK` entry missing or not executable | every rule is refused, and health FAILs (R17, R18), as with one guard today |
| the run guard's process can't start | blocked under the new field (R19), if the probe confirms it (R21) |
| a kit's prefix list leaves out a rule a plan needs | that rule is REFUSED at the dry run, and its task parks with the command, as for any refused rule |

## Security notes

Every change narrows what a run may do, except B-58. B-58 adds one allow rule, which lets the lead write
`docs/specs/backlog.md` through `kit-status`. That's a tracked file in the run's own checkout, and the morning report
lists what was filed. It can't mark an entry done or drop one (R23).

The keys are read from the kit's adapter, which the run guard already protects. `OVERLAY_*` and `GUARD_HOOK` aren't
read from a repo's config.

## Probe (R21)

To be done by day before S1's night, by the lead with the user's OK. It's one short model call outside the sandbox,
because the sandbox hides the Claude login. Write a scratch overlay whose `PreToolUse` hook command is a path that
doesn't exist, with `"onFailure": "block"`. Run one `claude -p --settings <it>` asking for `echo probe-ran`, and
check that the output has no `probe-ran`. Then run it once more without the field, as the control, where it should
run. Record here: the Claude Code version, both results, and the date.

- Result, 2026-12-17, Claude Code 2.1.352, by the lead with the user's OK: **blocked.** Two `claude -p --settings
  <file> --allowedTools "Bash(touch:*)"` calls, each asking for one `touch` of a marker file. Each settings file's only
  `PreToolUse` hook (matcher `Bash`) pointed at a path that doesn't exist. Control, without `onFailure`: the touch
  ran, and the marker file was made. With `"onFailure": "block"`: the call was refused ("a PreToolUse hook blocked it
  because the hook script ... doesn't exist"), and no marker file was made. The user's own settings files were merged
  as usual; the run's other overlay settings weren't in either file. R19 and R20 go ahead (R21).

## Locked edits (R24)

The user makes these on S1's stage branch, `ship/core-0-9-0-s1-core-0-9-0-overlay`, created from main once plan.md is
committed there, in one `test(T1)` commit, then switches back to main before the stage is prepared (D-3 A). On main
they would turn three locked tests red, and preflight verifies main. Each count was taken against every test file on main's
HEAD on 2026-12-17. The planner recounts them against HEAD before the night.

1. **`tests/fixtures/hawthorne-overlay-0.5.0.txt` (B-58, R22).** Six lines change:
   - In the `@@ web dry-run` section, after the line starting `kit-status decision show x D-1`, add this line. The
     command is padded with spaces to 42 characters, then one space:
     `kit-status backlog add --text-file f       sandboxed  no rule; runs in the sandbox, and the auto-mode classifier may still review it`
   - In the same section, `no rule, sandboxed: 17` becomes `no rule, sandboxed: 18`.
   - In `@@ web allow`, add `Bash(kit-status backlog add *)` just before `Bash(kit-status decision add *)`.
   - In `@@ workspace dry-run`, the same new line after its `kit-status decision show x D-1` line, and
     `no rule, sandboxed: 16` becomes `no rule, sandboxed: 17`.
   - In `@@ workspace allow`, the same new rule just before `Bash(kit-status decision add *)`.
2. **`tests/fixtures/kit-info-defaults.tsv` and `tests/fixtures/kit-info-full.tsv` (R1, R4, R9).** In each, right
   after the `OVERLAY_FORBIDDEN_SUMMARY` line, add three lines. The first two are the key alone; the third has a tab
   before `allow`:
   `OVERLAY_STAR_PREFIXES`, `OVERLAY_RULE_REFUSE`, and `OVERLAY_ASK_RULES<TAB>allow`.
   The full fixture gets the same lines, because `tests/test-kit-info.sh`'s demo adapter doesn't set these keys.
3. **`tests/test-kit-hooks-keys.sh` line 129 (R16, D-1 A).** `"GUARD_HOOK s"` becomes `"GUARD_HOOK a"`.
   Line 128's message stays as it is.

No render sum moves: no `agents/*.md` or `skills/*/SKILL.md` source changes.

## Formal model

None. The change is a handful of pattern checks and one more hook field. There are no new states, and no
concurrency: the gate and lint read files the run can't write.
