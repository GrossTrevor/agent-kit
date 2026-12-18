# core-0-9-0-overlay: plan

Stage S1 of the campaign core-0-9-0: the run overlay's guards (C-31, C-33, C-44, B-71, B-58). One spec, one stage
branch (`ship/core-0-9-0-s1-core-0-9-0-overlay`, by `mb_branch_for`, `lib/moab/stage.sh:10-12`), five tasks in a chain.
It runs unattended on the night of 2026-12-18, one foreground task at a time.
Inputs: requirements.md (R1-R27, M1, M2), design.md, tasks.md (T1-T5), decisions.md (D-1 A, D-2 B, both decided),
campaign.md (S1's exit criteria, Scope limits, Delegation). Every decision in the `repo` log is decided. Line numbers
are those of `97c3ad0`.

## Decisions

The planner's three questions were filed as D-3 to D-5 and answered by the user on 2026-12-17 (`decisions.md`):
- D-3 A: the locked edits go on S1's stage branch, never on main (R24 and design.md now say so).
- D-4 A: the web mock gets five added lines, including `OVERLAY_STAR_PREFIXES=npm test` and
  `OVERLAY_ASK_RULES=allow`; no locked edit beyond design.md's list.
- D-5 A: R11 now reads "apart from R19, R20 and R22", and R7 no longer says "before the kit's candidates".

Nothing here needs a production action. The pushes, PRs, merges and installs are the user's.

## Needs attention

1. **The locked edits go on the stage branch (D-3 A).** The lead gives the user these commands, as
   steps, once plan.md is committed on main: `git switch -c ship/core-0-9-0-s1-core-0-9-0-overlay main`; the six
   fixture lines, the two kit-info fixture blocks and `tests/test-kit-hooks-keys.sh:129` (design.md, Locked edits,
   recounted below) made with an editor; `git add` of those four files by name; a commit `test(T1): locked edits for
   core-0-9-0-overlay (the user's, design.md Locked edits)`; `git switch main`. Then `moab prep` and the user's start.
   R24 and design.md's "on main" then read "on the stage branch".
2. **The B-71 probe hasn't run** (design.md, Probe: "not run yet"). R21: the lead runs it by day, with the user's OK,
   outside the sandbox, and records the Claude Code version, both results and the date there before prep. If the line
   still says "not run yet", or shows the call wasn't blocked, T4 parks (R21) and T5 says so; T1-T3 go ahead.
3. **Web mock values (D-4 A).** Five added lines in `tests/mocks/web/kit/adapter.conf`.
4. **Reading of R11 and R7 (D-5 A, now in requirements.md).** R11's "byte for byte as 0.8.3" means: apart from B-58's row
   and rule (R22), `onFailure` (R19) and the lint's refusal of 0.8.3 overlays (R20). R7's core rules are its list:
   design.md's fixed groups, wherever `hw_needed` prints them.
5. **`kit-info --json` shows `GUARD_HOOK` as an array** once it's kind `a` (`bin/kit-info:92-98`), `[]` or
   `["<path>"]` where 0.8.3 gave a string. `get`, the table and `ka_get` read as before. No locked test reads it as a
   string. T5 lists it under behaviour changes.
6. **`refuse` covers the core's own rules too** (R12 says "each needed rule"). A user whose ask rules cover
   `git commit *` gets every commit rule REFUSED, and every task parks at its first commit. That is what `refuse`
   asks for; T5 says so in plain words.
7. **R10 lists only dry-run rows.** A rule added with `--add` that an ask rule covers is approved by the gate tonight
   under `allow` without being listed. T5 lists it under Known limits.
8. **T1's test file is renamed** from tasks.md's `tests/test-overlay-keys-0-9-0.sh` to
   `tests/test-kit-info-overlay-keys-0-9-0.sh`, because campaign.md's Definition of done asks for a
   `tests/test-kit-info-*` case for every new key. Test file layout is the run's to decide (Delegation, May decide).
9. **Every task is +1 review** (AGENTS.md): each fix round gets its own review before the merge, and its brief forbids
   changes beyond the findings it names. Budget one more round per review (D-2 B: M2 on 2026-12-20).

## Locked-file recount (every test file on `97c3ad0`)

Checked with every new key at its default, and with the web mock's added lines (D-4 A). Searched every test that
runs `hawthorne dry-run`, `overlay` (with `--add`), `lint-overlay`, `approve`, `start` or `resume`, the gate, or
`kit-info` (the table, `--json`, `get`, health) on either mock, and every reader of the fixtures, ADAPTER.md and
MIGRATION.md.

**design.md's list is right, line for line:**
- `tests/fixtures/hawthorne-overlay-0.5.0.txt`: the new row goes after `:31` (web) and `:81` (workspace); the counts
  are at `:41` (17 to 18) and `:90` (16 to 17); `Bash(kit-status backlog add *)` goes before `:58` and `:107` (the allow
  list is jq's `unique`, and `backlog` sorts before `decision`). The row is `sandboxed`: `hw_forbidden` passes it, the
  web mock's guard passes it, and the fixture's ask and allow rules don't match it (checked on `97c3ad0`). The row is
  36 characters, padded to 42, then one space.
- `tests/fixtures/kit-info-defaults.tsv` and `kit-info-full.tsv`: the three lines after `:66`
  (`OVERLAY_FORBIDDEN_SUMMARY`). The full fixture's demo adapter (`tests/test-kit-info.sh:43-97`) sets none of them, so
  its third line is `OVERLAY_ASK_RULES<TAB>allow` too. `GUARD_HOOK` at `:71` stays: a one-item list joins to the same
  text in `tests/test-kit-info.sh:24` and `:100`.
- `tests/test-kit-hooks-keys.sh:129`: `"GUARD_HOOK s"` to `"GUARD_HOOK a"`. Its `:136` filter passes the three new names.

**One more break, with design.md's mock values:** `tests/test-contract.sh:107` (D-4). Option A avoids it with no
locked edit; option B makes it a fifth locked file.

**No edit, but each holds the implementer to something:**

| locked test | what it pins | the constraint |
|---|---|---|
| `tests/test-contract.sh:74` | the table's `GUARD_HOOK +adapter +<path>` | a one-line list prints as one value (it does: `bin/kit-info:85-86`) |
| `tests/test-contract.sh:124-126` | a guard that can't run | keep the words "can't be run" in `hw_rule_problem`'s message, and health's line starting `FAIL adapter GUARD_HOOK` |
| `tests/test-contract.sh:128` | `.hooks.PreToolUse[0].hooks[0].command` | the run guard stays the first hook of the first `PreToolUse` group (T4) |
| `tests/test-contract-fold.sh:257`, `:263`, `:265` | `git rebase *`, `git rebase -i *` refused as rewriting history; `git log -p *` written, on both mocks | `git` is a web-mock prefix, and the web mock's ERE doesn't match `-i` or `-p` |
| `tests/test-hawthorne-overlay-cross-session.sh:110`, `tests/test-contract-fold.sh:257` | standalone `hawthorne lint-overlay <file>` passes | there `RUN_JSON` is unset under `set -u` (`bin/hawthorne:32`): the core-rule check reads `${RUN_JSON:-}` |
| `tests/test-moab.sh:175` | a campaign overlay holds `Bash(moab journal *)` on the web mock | the `moab` rows count as the core's in a campaign run, or the star rule refuses them |
| `tests/test-kit-info-health-key-refs-0-8-1.sh` | for every key, `{{NOT_A_KEY}}` and `{{<itself>}}`: health exits 1, never 2, no "unbound variable", a FAIL naming the key, later checks reached; both mocks as committed: no FAIL | the new health checks tolerate `ka_get` failing, and the web mock's values are valid |
| `tests/test-kit-health-precommit.sh:986-987` | health on the web mock prints what a pinned 0.6.x `kit-info` prints | new health checks print FAIL lines only, never a PASS or WARN for a good value |
| `tests/test-install-mocks.sh:195-198` | both mocks: health has no FAIL, no unknown-key WARN | as above |
| `tests/test-migration.sh` | every key new since 0.2.3 has one "New adapter keys" row with KA_KEYS' default | `(none)`, `(none)` and `allow`; `GUARD_HOOK` keeps its default, so a second (changed-kind) row is allowed (`keys-0.2.3.tsv:50`'s kind isn't read) |
| `tests/test-kit-info-fold.sh:208-240` | ADAPTER.md's "A run's overlay": one `RUN_FOLD_FIXUPS` row, the forbidden-list prose | add rows; keep the section's prose |

Nothing else moves: no `agents/*.md` or `skills/*/SKILL.md` source changes and no template names the keys, so no
render sum moves (`tests/fixtures/render-0.4.0.sha256`); `lib/hawthorne/policy.sh` doesn't change
(`tests/fixtures/policy-0.6.1.sh`); no test asserts on `hawthorne overlay`'s stdout beyond single lines, so R10's list
breaks none; the hand-written overlays in the guard tests (`{"permissions": {"allow": []}}`) are never linted; no test
counts dry-run rows or allow rules.

## Defaults taken (so nobody asks)

- *Sizes count the new tests*, as core-0-8-3's plan did, so T1-T4 are M where tasks.md says S.
- *Where the narrowing checks go:* right before `hw_forbidden` in `hw_rule_problem`, after the existing broad-rule
  checks, so 0.8.3's messages for broad rules stay first.
- *The core-rule check* is computed once per command, not per rule. A standalone `lint-overlay` reads the run named
  by `$HW_DIR/current` when there is one, and counts no `moab` rows otherwise (only stricter).
- *Ask rows for R10* are dry-run rows with outcome `prompt` whose rule column is `<rule> [<file>]`: not
  `excludedCommands …` and not `no rule, …`.
- *R15's "can't read":* the gate denies when listing or loading the settings files fails. A file that isn't valid
  JSON is skipped, as the dry run does and as Claude Code ignores it.
- *A prefix holding `*`* matches nothing, and health says nothing about it (the spec asks for no check).
- *R8's baseline* is the same code with both keys empty, which R2 makes 0.8.3's behaviour: the tests need no git history.
- *No e2e task:* `kit-info slots e2e` gives the kit's Playwright slot, for UI journeys and HTTP endpoints. This spec
  changes shell libraries and a hook; the new tests drive the real commands and hooks on scratch copies of both mocks.
- *No formal model* (design.md).

## How the tasks run

- One package; `agent-verify paths` shows no package graph. A task's verify is its named test files. The lead runs
  `agent-verify fast` (15-20 minutes, in the background, one at a time) after each merge into the stage branch, and
  `full` on T5's head. The `agent-verify` and `hawthorne` on PATH are the installed release, so only the new tests
  exercise this code.
- Inside each id, tests first: the test-writer commits only its new test files, `test(Tn): …`, red where the plan
  says so. The implementer runs `git merge --ff-only <the test-writer's branch>`, changes only the files it owns, and
  commits `feat(Tn): …` (T5: `docs(T5): …`). Only the implementer's branch merges into the stage branch. Each commits
  before it reports. A wrong committed test is fixed in another new file, never edited.
- T1 to T4 all edit `lib/hawthorne/overlay.sh`, so they run in order; each starts from a stage branch that holds the
  one before. A task that needs a file it doesn't own stops and reports it.
- **Every new test file** (R26): mode 100755 before its first commit; `shellcheck -x -S style` clean from the repo root
  (shellcheck 0.11: SC2329, and SC2154 for `printf -v` names); no run of twelve digits; `tests/test-clean.sh` passes.
  It sources `tests/lib.sh`, calls the core by path (`$CORE/bin/…`, `$CORE/hooks/…`), works under `$WORK` with a
  throwaway `HOME`, unsets the keys it sets, runs on both mocks, uses synthetic data, needs no git history, and
  measures no time. Capture first, then grep. Each guard-side requirement has both sides: the refused case and its
  nearest neighbour that passes. Text naming an env file, a `.kit/` path or the hook-skipping flag is written with the
  file tools or built from pieces.
- **Property cases** (R8) use a fixed seed, print it and the failing case, and fail if fewer than 200 cases ran.
- Commit named paths only, never `-A` or `.`.

## Tasks

### T1: The keys, the core's own rules and B-58
- goal: three new adapter keys, `GUARD_HOOK` as kind `a`, the core's own rules as their own function with
  `kit-status backlog add *`, their health checks, docs and web-mock values
- requirements: R1, R4 (the key), R6 (health), R7, R9, R14 (health), R16, R18, R22, R23, R25 (and R24, R26)
- size: M (code ~70 lines, docs ~25; the test ~200)
- milestones: M2
- deps: none
- owns:
  - test-writer: `tests/test-kit-info-overlay-keys-0-9-0.sh` (new)
  - implementer: `lib/adapter.sh` (three `KA_KEYS` rows right after `:82`, in design.md's order; `:87` kind `s` to `a`);
    `lib/hawthorne/overlay.sh` (`hw_needed` and the new `hw_core_rules` and `hw_is_core_rule` only); `bin/kit-info`
    (`cmd_health`, at `:665`); `ADAPTER.md` (rows in "A run's overlay" and the `GUARD_HOOK` row and `:514`'s
    paragraph); `MIGRATION.md` ("New adapter keys": three `(0.9.0)` rows and a `GUARD_HOOK` changed-kind row);
    `tests/mocks/web/kit/adapter.conf` (added lines only, D-4)
- verify: `bash tests/test-kit-info-overlay-keys-0-9-0.sh && bash tests/test-kit-info.sh && bash tests/test-kit-hooks-keys.sh && bash tests/test-contract.sh && bash tests/test-contract-fold.sh && bash tests/test-migration.sh && bash tests/test-kit-info-health-key-refs-0-8-1.sh && bash tests/test-kit-health-precommit.sh && bash tests/test-install-mocks.sh && bash tests/test-kit-info-fold.sh && bash tests/test-clean.sh`
- risk: medium. It changes the adapter contract (a key's kind) and health, which the installer refuses on; and
  `hw_needed`'s output is pinned byte for byte by the overlay fixture.
- **Red before the change:**
  - R1, R4, R9: each key once in `KA_KEYS`, in that order right after `OVERLAY_FORBIDDEN_SUMMARY`, with its kind,
    default and a description; with no adapter, `kit-info get` and `--json` give `[]`, `[]` and `"allow"`.
  - R16: `GUARD_HOOK` is kind `a` with an empty default; a scratch adapter with two `GUARD_HOOK` lines gives both, in
    order, from `get` and `--json`; one line reads as 0.8.3's.
  - R6, R14, R18 (health, both sides): an `OVERLAY_RULE_REFUSE` item that isn't a valid ERE (`grep -E` exits 2) is a
    FAIL naming it, and a valid one gives no line; `OVERLAY_ASK_RULES` set to `maybe`, `Allow` or empty is a FAIL
    ("is not allow or refuse"), and `allow` and `refuse` give no line; with two `GUARD_HOOK` lines, a missing or
    non-executable second entry is one FAIL naming that entry, both bad is two, both good is none. Health exits 1 on a
    FAIL.
  - R22: on both mocks the dry run prints `kit-status backlog add --text-file f` as `sandboxed` right after
    `kit-status decision show x D-1`, and the written overlay holds `Bash(kit-status backlog add *)`.
  - R25: ADAPTER.md's "A run's overlay" has a row per key (`none`, `none`, `` `allow` ``); MIGRATION.md has their
    `(0.9.0)` rows and the `GUARD_HOOK` changed-kind row; the web mock sets each new key.
- **Green already, pinned:** R23 with the written overlay: the gate approves
  `kit-status backlog add --kind follow-up --title t --text-file f`, and denies `kit-status backlog set B-1 done x`,
  `kit-status backlog list`, `kit-status backlog addx`, `kit-status backlog-add`, and the add with `; kit-status
  backlog list` after it.
- **Traps:** `hw_needed`'s output must not change but for the one row (the fixture). The fold row counts only while
  `RUN_FOLD_FIXUPS` is on, the `moab` rows only for a run with a campaign (`${RUN_JSON:-}`). `hw_core_rules` runs no
  `ka_call`. Health reads keys with `ka_get`'s failure tolerated (the key-refs test), and prints only FAIL lines.

### T2: C-31 and C-44: the star rule, the refuse rule and the guard list
- goal: `OVERLAY_STAR_PREFIXES` and `OVERLAY_RULE_REFUSE` in `hw_rule_problem` for rules that aren't the core's, and
  every `GUARD_HOOK` entry asked about every rule
- requirements: R2, R3, R4, R5, R6, R8, R17 (and R7's exemption, R26)
- size: M (code ~60 lines; the two tests ~300)
- milestones: M2
- deps: T1
- owns:
  - test-writer: `tests/test-hawthorne-overlay-narrowing.sh`, `tests/test-hawthorne-guard-hooks.sh` (new)
  - implementer: `lib/hawthorne/overlay.sh` (`HW_GUARD_HOOK`, `hw_guard_passes`, `hw_guard_clear_all`,
    `hw_rule_problem`)
- verify: `bash tests/test-hawthorne-overlay-narrowing.sh && bash tests/test-hawthorne-guard-hooks.sh && bash tests/test-contract.sh && bash tests/test-contract-fold.sh && bash tests/test-hawthorne-overlay-cross-session.sh && bash tests/test-hawthorne-second-opinion-0-8-0.sh && bash tests/test-moab.sh`
- risk: high. The overlay lint is what keeps a forbidden rule out of a run; the change must only narrow (R8) and fail
  closed (R6, R17).
- **Red before the change** (scratch copies of both mocks, with adapter lines added):
  - R3: with the prefix `npm test`: `npm test *` and `npm test --ci *` pass; `npm tester *` is refused naming
    `OVERLAY_STAR_PREFIXES`; a body without ` *` (`npm tester`) passes. A two-word prefix matches word for word
    (`mock-metrics log *` passes, `mock-metrics logs *` is refused). At the dry run (REFUSED row, left out of the
    overlay), `--add` and the lint of a hand-edited overlay.
  - R7: under prefixes that cover none of them, `git add *`, `<VERIFY_CMD> *`, `kit-status backlog add *` and the
    `hawthorne` rules pass, and so does a kit candidate with a core rule's body; `hawthorne fold *` passes only with
    `RUN_FOLD_FIXUPS=on`, and `moab journal *` only in a campaign run.
  - R4, R5: an `OVERLAY_RULE_REFUSE` ERE refuses a matching non-core body at the dry run, `--add` and the lint, naming
    the item; its neighbour that doesn't match passes; a core rule it matches passes; `kit-info forbidden` and the run
    guard's answer for the same command are unchanged.
  - R6: a bad ERE refuses every non-core rule, naming the item; the core's rules still pass.
  - R17: two guards that each block a different command: each command is refused naming "the kit's guard", a third
    passes; one entry not executable refuses every rule, with "can't be run" and that entry's path; in the dry run's
    batch check, both guards must clear the list, and a list with one blocked rule refuses only that rule.
  - R8 [PROPERTY]: at least 200 generated bodies (words, flags including `-f` and `--force`, ` *` endings, shell
    syntax, URLs, `git` subcommands, `bash`/`npm run` heads): every body refused with both keys empty is still refused
    with random prefixes and EREs set.
- **Green already, pinned:** R2: with both keys empty, the dry run's stdout, the overlay and `--add`'s answers equal
  the same scratch run with the key lines absent; one `GUARD_HOOK` line behaves as before.
- **Traps:** capture `grep`'s status explicitly (exit 2 is a bad ERE) and feed the body as a here-string, never a pipe
  (`pipefail`). `${RUN_JSON:-}` in a standalone `lint-overlay`. Keep "can't be run" in the message
  (`tests/test-contract.sh:125`). `HW_GUARD_CLEARED` is set only when every guard clears the list.

### T3: C-33: ask rules overnight
- goal: the ask-rule list in `hawthorne overlay`, `OVERLAY_ASK_RULES=refuse` at the dry run, `--add`, the lint and
  the gate
- requirements: R10, R11, R12, R13, R14 (acting as refuse), R15 (and R26)
- size: M (code ~60 lines, the gate ~20 of them; the test ~250)
- milestones: M2
- deps: T2
- owns:
  - test-writer: `tests/test-hawthorne-ask-rules.sh` (new)
  - implementer: `lib/hawthorne/overlay.sh` (`hw_rule_problem`'s ask check, `cmd_dry_run`, `cmd_overlay`);
    `hooks/hawthorne-gate.sh`
- verify: `bash tests/test-hawthorne-ask-rules.sh && bash tests/test-contract.sh && bash tests/test-contract-fold.sh && bash tests/test-agents-one-git-command.sh && bash tests/test-hawthorne-settings-files.sh && bash tests/test-hawthorne-guard-r6-0-6-2.sh`
- risk: high. The gate answers every prompt of the night; it must deny on any failure and do no more work under the
  default (its 7-second deadline, `tests/test-hawthorne-guard-r6-0-6-2.sh`, run with no other `agent-verify` going).
- **Red before the change** (a throwaway `HOME` whose settings hold ask rules; `HW_EXTRA_MANAGED_DIR` for a managed
  file):
  - R10: with an ask rule over some needed rules, `hawthorne overlay`'s stdout lists each such rule with its ask rule
    and file, the "gate approves these without asking" sentence and the `OVERLAY_ASK_RULES=refuse` sentence, before
    "Ask the user". With no ask rule covering a needed rule, no list.
  - R12: under `refuse`, the dry run marks each such rule REFUSED naming the ask rule and file, and the overlay leaves
    it out; `--add` and the lint refuse a body an ask rule matches as its words (`git commit -m *` under
    `Bash(git commit *)`) or as its words plus ` x` (`make deploy` under `Bash(make deploy *)`); the neighbour
    (`git status`) passes.
  - R13: under `refuse`, the gate denies with its park text a command an ask rule matches, even with an overlay allow
    rule for it, also after `cd <worktree> &&`; it approves an allowed command no ask rule matches.
  - R14: `Refuse`, `yes` and an empty value act as `refuse` at the dry run, `--add`, the lint and the gate.
  - R15: under `refuse`, a managed-settings directory the gate can't list (mode 000; skipped as root, saying so) denies.
- **Green already, pinned:** R11: under `allow` (unset and set), the dry run's stdout and the overlay equal each other
  and the fixture's shape, the lint passes, and the gate approves the ask-covered allow rule, as 0.8.3 did; R15's
  unreadable directory under `allow` still gets an approval (the gate doesn't read settings then).
- **Traps:** the gate reads the key with `ka_val` (no subshell) and sources `lib/hawthorne/overlay.sh` only under
  `refuse`, with `MAIN` set to its own `$main`; `hw_load_settings` exits 2 on failure, so call it in a subshell and
  answer deny. Anything but `allow` is `refuse`, everywhere the key is read. Don't touch `hooks/hawthorne-guard.sh`
  or `lib/hawthorne/policy.sh`.

### T4: B-71: the run guard blocks on failure
- goal: `"onFailure": "block"` on the run guard's hook object, the lint refusing an overlay without it, and the
  MIGRATION.md re-approval line
- requirements: R19, R20, R21 (its park rule) (and R26)
- size: M (code ~3 lines, MIGRATION.md ~8; the test ~130)
- milestones: M2
- deps: T3
- owns:
  - test-writer: `tests/test-hawthorne-overlay-onfailure.sh` (new)
  - implementer: `lib/hawthorne/overlay.sh` (`hw_overlay_json` only); `MIGRATION.md` (a new `## 0.8.3 to 0.9.0`
    section at the end, if none exists, holding the re-approval line; S9 completes it)
- verify: `bash tests/test-hawthorne-overlay-onfailure.sh && bash tests/test-hawthorne-overlay-cross-session.sh && bash tests/test-contract.sh && bash tests/test-hawthorne-guard-tighten.sh && bash tests/test-migration.sh && bash tests/test-moab.sh`
- risk: high. It changes the run's hook wiring (AGENTS.md: only after a re-probe), and every approved 0.8.3 overlay
  stops starting until it is rewritten and approved again.
- **Before it starts:** design.md's Probe line must record that the call was blocked. Otherwise it parks (R21).
- **Red before the change:**
  - R19: the written overlay's `hawthorne-guard.sh` hook object has `"onFailure": "block"`, and it is the only hook
    object with the key (the gate's has none), on both mocks.
  - R20: the lint refuses the written overlay with the field deleted (an overlay as 0.8.3 wrote it), set to `"warn"`,
    `"Block"`, `false` or `null`, moved to the group, or added to the gate's hook; `approve` refuses each; `start` and
    `resume` refuse an overlay edited so after approval and start no lead session; rewritten and approved again, each
    goes ahead. MIGRATION.md says an overlay from 0.8.3 needs `hawthorne overlay` and `hawthorne approve` again.
- **Green already, pinned:** the written overlay passes the lint; its first `PreToolUse` hook's command is still
  `hooks/hawthorne-guard.sh` (`tests/test-contract.sh:128`).

### T5: Release notes
- goal: `release-notes.md` with the behaviour changes, the new keys and defaults, the MIGRATION lines and the known
  limits
- requirements: R27
- size: S (docs ~80 lines)
- milestones: M2
- deps: T4
- owns: `docs/specs/core-0-9-0-overlay/release-notes.md` (new). No test-writer: it changes no code.
- verify: `bash tests/test-clean.sh`
- risk: low. Docs only; S9 copies them into CHANGELOG.md.
- **Must hold:** Needs attention 5, 6 and 7; T4's outcome (or its park, naming R21); the test files from
  `git diff --name-only main HEAD -- tests/`, checked again after every fix round; open review findings under Known
  limits (a run can't file them until B-58 ships in the installed release).

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | M | - | M2 | The keys, the core's own rules and B-58 |
| T2 | M | T1 | M2 | C-31 and C-44: the star rule, the refuse rule and the guard list |
| T3 | M | T2 | M2 | C-33: ask rules listed at prep, refused on request |
| T4 | M | T3 | M2 | B-71: the run guard blocks on failure |
| T5 | S | T4 | M2 | Release notes |

```mermaid
graph LR
  T1["T1 keys, core rules, B-58"] --> T2["T2 C-31, C-44"]
  T2 --> T3["T3 C-33"]
  T3 --> T4["T4 B-71"]
  T4 --> T5["T5 release notes"]
```
