# core-0.3.1: plan

Input: requirements.md (R1-R30, M1-M4), design.md, tasks.md (T1-T16), decisions.md (D-1: A, D-2: A, D-3: A, all
decided 2026-11-23), and repo D-2: A (narrow `ts-eval`). This plan keeps tasks.md's sixteen ids and their order:
T1 first, then seven test/implementation pairs, then T16. T14 and T15 are in scope (D-2: A). D-3 is done on main
(`0e7ce8f`).

## Open questions

Two briefs, not filed yet, because this checkout is a linked worktree. The lead files them from the main checkout with
`kit-status decision add core-0.3.1 --file docs/proposals/core-0.3.1-plan-q<n>.md --by web-planner`. kit-status
assigns the ids, so they become D-4 and D-5 in filing order. Then the user answers with `/decide core-0.3.1`. q2 blocks
earlier than q1, so file it first.

- **`docs/proposals/core-0.3.1-plan-q2.md`: the test-only tasks are red until their pair lands.**
  - T2, T4 … T14 commit a test that fails until the next id. `agent-verify fast` runs every `tests/test-*.sh`, so one
    red test merged on its own turns every other task's fast red.
  - This plan is written as option A: each pair is one branch with two commits. `test(Tn)` comes from the
    test-writer, and `feat(Tn+1)` comes from the implementer. The lead merges the pair once, after the implementation's
    verify passes.
  - The default (A) is safe to take for an interactive lead. Under `/hawthorne`, B (fold each pair into one id) is
    needed instead.
- **`docs/proposals/core-0.3.1-plan-q1.md`: preflight's `--disallowedTools` check breaks four locked tests.**
  - The cause is that the locked `tests/stub-claude.sh:5` `--help` line lacks the flag. It blocks T11's preflight part
    only.
  - The recommendation is A: T1 also adds the one word, under the same allow-test-edits window. That amends R2 to two
    files.
  - Default if nobody decides: B. T11 ships without the `--disallowedTools` preflight check (T10 drops that case), and
    the check goes to 0.4.0. Everything else in T10 and T11 proceeds either way.
- **Settled by the spec or the code, noted so nobody asks again:**
  - *R14's Moab clause* needs no Moab change and gets no new test. `lib/moab/stage.sh:255` runs `HW preflight` and
    sets `PF_BAD=1` on a non-zero exit (`:259`), so a new preflight FAIL fails Moab's preflight. `lib/moab/` is
    on the must-not-change list, and `tests/test-moab.sh` is slow and locked.
  - *R9: ids inside a step's command line.* R9 asks for ids redacted and every step command byte-for-byte. Those two
    conflict only if a command holds a 12-digit run. Design §4 says commands hold paths and branch names, and run ids
    are `%Y%m%dT%H%M%SZ` (`lib/hawthorne/run.sh:315`). T6 uses commands with no 12-digit run, so the rule is checked
    as the spec states it.
  - *R11's `=` form.* The test can only show it against a stub. That the real CLI's variadic `--disallowedTools`
    doesn't consume the next word in `--disallowedTools=X` form is design §5's claim. The verifier checks it once
    with the real `claude` (step in T9).
- **No production action.** Nothing here is deployed, migrated or published. `tools/make-release.sh` and syncing
  into the kits (M3's tarball, M4) are the user's.

## Drift: the cited sources against the code (read 2026-11-24 at `1f5e165`)

No file under `lib/`, `tools/`, `rules/` or `tests/` changed between the spec's base `32f12ad` and `1f5e165`, so every
cited line range still holds. Some of what the code shows wasn't in the spec:

1. **`tools/kit-install.sh:158` vs `:160`.**
   - Design §7 says the new call gets "the settings file the installer merges into (the `INSTALL_*` target)". That
     file is `USER_SETTINGS=$HOME/.claude/settings.json`, which isn't an adapter key.
   - It's assigned at `:160`, after the probe call at `:158`. T13 moves that assignment above the call; it adds no
     second reader.
2. **`tests/stub-claude.sh:5`.** The shared stub's `--help` lacks `--disallowedTools` (q1 above).
3. **`lib/status/decisions.sh:21`.**
   - `.blocks` is split on `[,/\s]+` (commas, slashes and blanks), not only blanks.
   - `:179` matches task ids against `$free`, which K-1 changes to items. R22 says matching stays on tokens, so T15
     keeps a token list for `:179` and builds the item list only for the Unblocked text (`:168`, `:177`).
4. **`lib/hawthorne/report.sh:307-324`.** `hw_write_report` ends a line later than cited. It's called from
   `report.sh:327` and `session.sh:272`, and T7 changes only the function, so `session.sh` stays T9's alone.
5. **`rules/CORE-RULES.md`.** "Unattended runs" is at `:76`, after "Copy-ready steps" (`:47`), which sits after
   "Decision briefs" (`:12`). `tests/test-steps-docs.sh:96-98` checks that order. T9 adds a line inside the section
   and moves no heading.
6. **`README.md:32`.** The `lib/` row lists the lib files by name, and the new `lib/redact.sh` isn't in the spec's
   change list. T16 adds the name to that row. It's one word in a row `tests/test-release-files.sh` (R57) doesn't pin.
7. **The `MIGRATION.md` and `ADAPTER.md` tests.**
   - `tests/test-migration.sh:129-143` wants R51's six `##` headings, once each and in order. A `## 0.3.0 to 0.3.1`
     section goes at the end of the file, with no key table.
   - `tests/test-install-mocks.sh:201-241` and `test-pipeline-keys.sh:158` read ADAPTER.md's key tables. The two
     environment variables go in prose, not as table rows (R26).
8. **`/etc/claude-code/`.** It doesn't exist on this box, but it may on others.
   - T10 asserts the relative order of `HW_EXTRA_MANAGED_DIR`'s files and their place after any real managed files,
     never the whole list.
   - T8's and T10's own stub `claude --help` must print all four flags (`--settings --permission-prompts
     --permission-mode --disallowedTools`), so their preflight passes both before and after T11.
9. **semgrep under the sandbox.** `semgrep --version` waits out its timeout (CLAUDE.local.md). T4's availability
   probe needs a short `timeout`, so `tests/run.sh` never hangs, and it prints `# SKIP` (design §3).

## How it runs

- **One package.** `agent-verify paths` shows one root and no `package.json`. `fast` is `tests/run.sh`: every
  `tests/test-*.sh`, then shellcheck on `bin/*`, `lib/*.sh`, `lib/*/*.sh`, `hooks/*.sh`, `tests/*.sh`
  and `tools/*.sh` (`tests/run.sh:7,11`). It takes about 3 minutes, and `lib/redact.sh` is picked up by the
  `lib/*.sh` glob.
- **Pairs (q2: A).**
  - T2+T3, T4+T5, T6+T7, T8+T9, T10+T11, T12+T13 and T14+T15 each live on one pair branch. The test-writer commits
    first (`test(Tn): …`), touching only its test file.
  - The implementer then commits on the same branch (`feat(Tn+1): …`), touching only its owned files. It never
    edits the test (it's locked once committed).
  - A test task's own verify is "red on exactly the cases it names" and is pasted as such. The pair merges into
    `ship/core-0.3.1` once, after the implementation's verify passes.
- **Locked tests.** The new test files are new. The only existing test edits are T1's (D-1: A), plus
  `tests/stub-claude.sh:5` if q1 is A. The user has created `.agent/allow-test-edits` in the main checkout, and
  linked worktrees honour it (`lib/kit-common.sh:41`). Delete it once T1 merges.
- **Before each new test file's first commit (R29):**
  - mode 100755 (`git ls-files -s`);
  - `shellcheck -x -S style` clean from the repo root;
  - no literal run of twelve digits; ids are built with `printf '%s%s' 123456 789012`;
  - both mocks where the code reads the adapter.
- **`full` doesn't run in task worktrees.** The lead runs `agent-verify full` on `ship/core-0.3.1` after T16 merges.
  Then the lead runs `tools/release-check.sh` in the background: it runs the release's own `tests/run.sh` in a scratch
  copy of `tests/mocks/web`.
- **No e2e task.** No browser journey changes. The user-visible changes are CLI output (the status report, the morning
  report, the dry run and preflight). Each is covered end to end by its pair's test, which drives the real `bin/`
  script under `tests/lib.sh`'s throwaway HOME.
- **Extra review round (AGENTS.md).** T13 changes the installer. After its review's fix round, that fix round gets its
  own review before the pair merges. Budget one more round.
- **Sizes.** tasks.md calls every task S. Here the sizes come from estimated changed lines. Test files with both
  mocks and property cases run about 60-150 lines, so they're M. No task is L.

## Tasks

### T1: The approved edit to the release-files test (D-1: A)
- goal: relax `tests/test-release-files.sh`'s 0.3.0 pins to MAJOR.MINOR.PATCH plus a matching dated heading
- requirements: R1, R2
- size: S
- milestones: M2, M3, M4
- owns:
  - `tests/test-release-files.sh`: the R54 block (`:33-47`) and the header's first bullet (`:6-7`) only;
  - `tests/stub-claude.sh:5` (append `--disallowedTools` to the `--help` echo), only if q1 is A.
- deps: none
- verify:
  - `bash tests/test-release-files.sh` passes on 0.3.0 as it stands.
  - With `RELEASE_ROOT` pointed at a scratch copy that has VERSION `0.3.1` and no matching heading, it fails, on the
    heading case only.
  - The same with VERSION `0.3` fails the version case.
  - Then `agent-verify fast`.
- risk: medium. It's the one sanctioned locked-test edit. It must change only the R54 block and the header (R2): no
  other check, and not the vendored-copy check (`:17-20`). The diff gets read line by line in review.

### T2: Tests for C-17 (manifest order in the e2e slot brief)
- goal: prove the brief prints manifests in `LC_ALL=C` order, byte-identical whatever the creation order
- requirements: R3
- size: M
- milestones: M2, M3, M4
- owns: `tests/test-slot-brief-manifest-order.sh` (new)
- deps: T1
- verify:
  - `bash tests/test-slot-brief-manifest-order.sh` is red only on the order cases, on both mocks.
  - Both the one-line form (≤3 manifests) and the "N manifests, e.g." form (>3, `lib/slots/brief.sh:102-105`) are
    covered.
  - The R29 checks.
- risk: low. It's test-only and uses `$WORK` trees.

### T3: Sort the manifests once after the scan
- goal: `ksb_brief` sorts `KSB_MAN` with `LC_ALL=C sort -u` after the scan, guarded for the empty array (design §2)
- requirements: R3, R4
- size: S
- milestones: M2, M3, M4
- owns: `lib/slots/brief.sh`
- deps: T2
- verify: `bash tests/test-slot-brief-manifest-order.sh && bash tests/test-slot-brief-library-length.sh && agent-verify fast`
- risk: low. It's a print order. The locked `test-slot-brief-library-length.sh` must pass unchanged (R4).

### T4: Tests for C-25 (`ts-eval` and the construct call)
- goal: semgrep with the js pack's rules on `$WORK` fixtures. The construct shape isn't flagged, and R6's six still are.
- requirements: R5, R6
- size: M
- milestones: M2, M3, M4
- owns: `tests/test-verify-js-ts-eval-construct.sh` (new)
- deps: T1
- verify:
  - `bash tests/test-verify-js-ts-eval-construct.sh` is red only on the not-flagged cases (`this, id, {…}` and
    `this, a.b, {…}`) where semgrep runs.
  - Where it can't run, it prints `# SKIP semgrep unavailable` and counts nothing.
  - The probe is bounded by a short `timeout`, and semgrep runs with `--metrics=off --config <rules.yml>`.
  - The R29 checks.
- risk: low. It's test-only. The trap is a SKIP that hides a real failure, so the verifier must paste one run where
  semgrep really ran (design §3).

### T5: Narrow `ts-eval` for the construct call (repo D-2: A)
- goal: add `pattern-not: new Function(this, $ID, {...})` and a comment naming the shape and no library
- requirements: R5, R6, R30
- size: S
- milestones: M2, M3, M4
- owns: `lib/stacks/js/rules.yml`
- deps: T4
- verify:
  - `bash tests/test-verify-js-ts-eval-construct.sh && agent-verify fast`.
  - One pasted run outside the sandbox, or anywhere semgrep works, showing the test's cases counted, not skipped.
- risk: medium. It narrows a security scanner rule that every kit's `full` uses. It's kept to the pinned shape
  (`this` first, an object literal last), and R6's still-fires cases are the guard. `tests/test-clean.sh` and a read
  of the comment cover R30.

### T6: Tests for C-16 (redaction)
- goal: status-report and morning-report redaction cases, adjacency, idempotence, and the error naming the config
  file
- requirements: R7, R8, R9, R10
- size: M
- milestones: M2, M3, M4
- owns: `tests/test-status-report-adjacent-ids.sh` and `tests/test-hawthorne-report-redaction.sh` (both new)
- deps: T1
- verify:
  - Both are red only on the redaction, error-name and warning cases.
  - The R8 case runs on `tests/mocks/web` and `tests/mocks/workspace`, and expects each mock's first `REPO_CONFIG`
    entry (`kc_config_name`).
  - The morning report is built from a synthetic run state. Its step commands hold paths and branch names, and no
    12-digit run (see Open questions).
  - The R29 checks.
- risk: low. It's test-only with synthetic ids, built at run time (R29, `tests/test-clean.sh:24-25`).

### T7: Shared id rules in `lib/redact.sh`, used by both reports
- goal:
  - the new `lib/redact.sh` (`REDACT_ARN_SED`, `REDACT_ID12_SED` looped, `redact_ids <root>` exiting 3 on bad
    patterns);
  - `report_scrub` takes its ARN and 12-digit rules from it;
  - `report.sh:40` names `$(kc_config_name)`;
  - `hw_write_report` pipes through `redact_ids "$MAIN"` before the `mv`, with the warning line on exit 3.
- requirements: R7, R8, R9, R10
- size: M
- milestones: M2, M3, M4
- owns: `lib/redact.sh` (new), `lib/status/report.sh`, `lib/hawthorne/report.sh`
- deps: T6
- verify: `bash tests/test-status-report-adjacent-ids.sh && bash tests/test-hawthorne-report-redaction.sh && agent-verify fast`
- risk:
  - medium. It's a new shared library sourced by two commands. It stays in this one task because its only consumers
    are in this task's files.
  - It needs no subshell per line. `cfg_get` and `kc_config_name` come from `lib/common.sh`, which both `bin/`
    scripts already source.
  - The morning report must never be lost to a bad pattern (R10). The locked `test-steps-report*.sh` reports must
    come out unchanged: the mocks set no `IDENTIFIER_PATTERNS`, and their reports hold no 12-digit runs.

### T8: Tests for C-29 (run identity)
- goal: a stub `claude` records env and argv. `HAWTHORNE_RUN` is the run id, `--disallowedTools=AskUserQuestion` is
  in argv, the prompt is last, and CORE-RULES names `HAWTHORNE_RUN`.
- requirements: R11, R12
- size: M
- milestones: M2, M3, M4
- owns: `tests/test-hawthorne-session-env.sh` (new)
- deps: T1
- verify:
  - `bash tests/test-hawthorne-session-env.sh` is red on the env, argv and CORE-RULES cases.
  - Its stub's `--help` prints all four flags (drift 8), so it passes before and after T11.
  - The R29 checks.
- risk: low. It's test-only. It must not depend on the shared `tests/stub-claude.sh`.

### T9: The launcher sets `HAWTHORNE_RUN` and turns `AskUserQuestion` off
- goal:
  - `hw_segment` (`lib/hawthorne/session.sh:206-216`) adds `--disallowedTools=AskUserQuestion` to `args` and
    launches with `HAWTHORNE_RUN="$RUN" claude "${args[@]}" "$prompt"`;
  - CORE-RULES "Unattended runs" gains design §5's one sentence.
- requirements: R11, R12
- size: S
- milestones: M2, M3, M4
- owns: `lib/hawthorne/session.sh`, `rules/CORE-RULES.md`
- deps: T8
- verify:
  - `bash tests/test-hawthorne-session-env.sh && bash tests/test-steps-docs.sh && agent-verify fast`.
  - The verifier also runs the real `claude --help`, and one `claude -p --disallowedTools=AskUserQuestion '<short
    prompt>'` outside the sandbox, to show the prompt isn't swallowed (Open questions).
- risk:
  - medium. It changes every run's launch argv.
  - `HAWTHORNE_RUN` is a hint only: no guard or hook may trust it (design §5), and review checks that nothing reads it.
  - The locked runs in `test-contract.sh`, `test-steps-report*.sh` and `test-moab.sh` go through this launcher with the
    shared stub, which ignores extra args.
- Doesn't touch `run.sh`. Preflight's `--disallowedTools` check is T11's.

### T10: Tests for C-30 (settings files) and C-29's preflight check
- goal:
  - `HW_EXTRA_MANAGED_DIR` in `$WORK` (add-only).
  - A non-JSON user or project file: the dry run warns naming it, and preflight FAILs naming it.
  - An empty file is still silent.
  - The drop-ins are read in `a` then `b` order, after `managed-settings.json`.
  - A drop-in's deny rule shows in the dry run, and a non-JSON drop-in FAILs preflight.
  - A `claude` without `--disallowedTools` FAILs preflight (only if q1 is A).
- requirements: R13, R14, R15, R16, R11
- size: M
- milestones: M2, M3, M4
- owns: `tests/test-hawthorne-settings-files.sh` (new)
- deps: T1
- verify:
  - `bash tests/test-hawthorne-settings-files.sh` is red on the warning, FAIL, drop-in and flag cases. It stays green
    on the empty-file case, which is 0.3.0's behaviour.
  - Order assertions are relative (drift 8). The test can't create files under `/etc`, so R15's add-only rule
    (the variable never hides `/etc/claude-code`) is checked by T11's review of `hw_settings_files`, not by a case.
  - The R29 checks.
- risk: low. It's test-only. It must not touch the real `/etc/claude-code`.

### T11: Settings drop-ins, bad-file warnings, preflight checks
- goal:
  - `hw_settings_files` adds `/etc/claude-code/managed-settings.d/*.json` (`LC_ALL=C`), then `HW_EXTRA_MANAGED_DIR`'s
    files;
  - a new `hw_settings_bad`;
  - the dry run's warning (stderr and listing);
  - `cmd_preflight` gets the parse check, and the `--disallowedTools` grep at `run.sh:157-159` (only if q1 is A).
- requirements: R13, R14, R15, R16 (and design §5's preflight check)
- size: M
- milestones: M2, M3, M4
- owns: `lib/hawthorne/overlay.sh`, `lib/hawthorne/run.sh`
- deps: T10. If q1 is A, T1 (the stub edit) must have merged first, which it has, through T10.
- verify: `bash tests/test-hawthorne-settings-files.sh && bash tests/test-contract.sh && agent-verify fast`
- risk:
  - high. It's what a run's overlay and preflight read. A reader that silently drops a file loses the user's deny rules
    for the night.
  - The env var must only add, never replace (R15).
  - `hw_merged_sandbox` reads the same list, so the overlay's sandbox block changes only when a drop-in exists.
  - `lib/hawthorne/policy.sh` and the hooks stay untouched (must-not-change).

### T12: Tests for C-14 (the sandbox probe)
- goal:
  - Stub `bwrap` and `uname` with `KI_PROBE_SLEEP=0`.
  - Fail-once-then-work gives true.
  - R21's 32 combinations: existing true, false, absent or unreadable, × success on try 1, 2 or 3 or never, × the
    opt-in.
  - A fresh install with a failing probe gives false, with 0.3.0's warning.
  - The probe's argv is the full form.
  - A full `tools/kit-install.sh` with an existing true and a failing bwrap keeps true.
- requirements: R17, R18, R19, R20, R21
- size: M
- milestones: M2, M3, M4
- owns: `tests/test-install-sandbox-retry.sh` (new)
- deps: T1
- verify:
  - `bash tests/test-install-sandbox-retry.sh` is red on the retry, never-downgrade and argv cases.
  - The locked `bash tests/test-install-hooks.sh` still passes.
  - It runs under `tests/lib.sh`'s throwaway HOME, and uses `tests/install-fixtures.sh` read-only for the full
    install.
  - The R29 checks.
- risk: low. It's test-only. It never runs the real bwrap, or the installer against the real HOME (AGENTS.md).

### T13: `ki_sandbox_setting`: retry, and never downgrade a true
- goal:
  - a new `ki_sandbox_setting <var> <existing settings file>` in `lib/install/hooks.sh` (design §7), with
    `ki_sandbox_fail_closed` unchanged (R20);
  - `tools/kit-install.sh` moves `USER_SETTINGS=` above the call at `:158` and calls the new function with it
    (drift 1).
- requirements: R17, R18, R19, R20, R21
- size: M
- milestones: M2, M3, M4
- owns: `lib/install/hooks.sh`, `tools/kit-install.sh`, and `lib/install/settings.sh` only if the merge order turns out
  to need it (design §7 expects not)
- deps: T12
- verify: `bash tests/test-install-sandbox-retry.sh && bash tests/test-install-hooks.sh && bash tests/test-install.sh && agent-verify fast`
- risk:
  - high. It's the installer, and it decides a security setting. The new rules must never write false over a true or
    an unknown without `KI_ALLOW_SANDBOX_FAIL_OPEN=1`.
  - Every check still runs before the first write.
  - **One more review round before the merge:** the fix round of T13's review gets its own review (AGENTS.md).

### T14: Tests for K-1 and K-2 (decision log)
- goal:
  - `[blocks: core 0.3.1]` answers "Unblocked: core 0.3.1".
  - `[blocks: T3, T4 follow-up; M2]` gives three items.
  - An item held by another open decision goes under "Still waiting".
  - Confirming a `decided-by-hawthorne` entry leaves one `**Decided:**` and one `**Unblocked:**`, the user's answer
    above Hawthorne's.
  - The task-blocking output is unchanged.
- requirements: R22, R23, R24
- size: M
- milestones: M2, M3, M4
- owns: `tests/test-status-decision-unblocked.sh` (new)
- deps: T1
- verify:
  - `bash tests/test-status-decision-unblocked.sh` is red on the Unblocked-text and confirm cases. It stays green on
    the task-blocking case.
  - It runs on a scratch spec in `$WORK`, with briefs written as files.
  - The R29 checks.
- risk: low. It's test-only.

### T15: Unblocked by item, and one Decided date on confirmation
- goal:
  - `dec_json` gains `blocks_text` (split on `[,;]`, trimmed). `.blocks` is unchanged.
  - Both Unblocked builders (`decisions.sh:168` and `:173-177`) list free items, and `:179` keeps matching on
    tokens (drift 3).
  - `dec_set_status` replaces a `**Decided:**` already on the status line, puts the user's block above Hawthorne's,
    and drops the earlier `**Unblocked:**`.
- requirements: R22, R23, R24
- size: M
- milestones: M2, M3, M4
- owns: `lib/status/decisions.sh`
- deps: T14
- verify: `bash tests/test-status-decision-unblocked.sh && agent-verify fast`
- risk:
  - medium. It rewrites a tracked log (`decisions.md`). The entry-count guard (`:126-127`) must stay.
  - R24: no existing log is rewritten.
  - `hawthorne decide` and the locked `test-contract.sh` decide cases go through this file, and must pass unchanged.

### T16: The release
- goal:
  - VERSION `0.3.1`.
  - `## 0.3.1 (<date>)` in CHANGELOG, calling out C-14, C-16, C-25, C-29, C-30, K-1 and K-2 (R25).
  - MIGRATION.md's `## 0.3.0 to 0.3.1` section at the end of the file (drift 7, R27).
  - ADAPTER.md documents `KI_ALLOW_SANDBOX_FAIL_OPEN`, `HAWTHORNE_RUN` and the test-only `HW_EXTRA_MANAGED_DIR` (by
    name) as environment, in prose, not in a key table (R26).
  - README's `lib/` row names `redact.sh` (drift 6).
  - Read every added line for kit, person, host and cloud names (R30).
- requirements: R25, R26, R27, R28, R30
- size: M
- milestones: M2, M3, M4
- owns: `VERSION`, `CHANGELOG.md`, `MIGRATION.md`, `ADAPTER.md`, `README.md` (the `lib/` row at `:32` only)
- deps: T1, T3, T5, T7, T9, T11, T13, T15
- verify:
  - In its worktree: `bash tests/test-release-files.sh && bash tests/test-migration.sh && bash tests/test-kit-info.sh
    && bash tests/test-clean.sh && agent-verify fast`.
  - **Needs a build to prove it.** After merging, the lead runs `agent-verify full` on `ship/core-0.3.1`. Then the
    lead runs `tools/release-check.sh` in the background, and it must print `release-check: PASS 0.3.1` (R28, M3).
- risk: medium. It's the release contract. VERSION and the CHANGELOG heading must land in the same commit, or
  `test-release-files.sh` fails. `KA_KEYS` and `KA_FUNCTIONS` stay unchanged (R26), which the locked
  `test-kit-info.sh` and `test-migration.sh` check.

## Parallel waves and shared files

| wave | tasks | starts when |
|---|---|---|
| 1 | T1 | now (D-1: A; the allow-test-edits file is in place) |
| 2 | T2, T4, T6, T8, T10, T12, T14 (test-writers, 7 in parallel) | T1 merged |
| 3 | T3, T5, T7, T9, T11, T13, T15 (implementers, each on its pair's branch) | its own test task committed |
| 4 | T16 | every pair merged |

Wave 3's tasks don't wait for each other: each starts as soon as its own test task's commit is on the pair branch.

**No two parallel tasks own the same file.** These are the places a clash could have hidden, checked one by one:
- **Hawthorne.** T7 owns `lib/hawthorne/report.sh` only, T9 `session.sh` only, and T11 `overlay.sh` and `run.sh`.
  - `session.sh:272` calls `hw_write_report`, but T7 changes only the function's body in `report.sh`.
  - T9 doesn't need `run.sh`: the `--disallowedTools` preflight grep (`run.sh:157-159`) is T11's, as tasks.md
    assigns it.
- **Status.** T7 owns `lib/status/report.sh`, and T15 owns `lib/status/decisions.sh`. They're separate files, and
  neither sources the other.
- **The new library.** `lib/redact.sh` is new and owned by T7 alone. No other task sources it.
- **Rules.** `rules/CORE-RULES.md` is T9's alone. T16 touches ADAPTER, CHANGELOG, MIGRATION, README and VERSION.
- **Test files.** All seven test files are new and distinct. `tests/stub-claude.sh` is touched only by T1, and only
  if q1 is A.
- **Runtime coupling, not files.**
  - T8's and T10's private stubs must list `--disallowedTools` in `--help` (drift 8).
  - T11's preflight change affects every test that runs preflight with the shared stub (q1).

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | S | - | M2,M3,M4 | Approved edit to test-release-files.sh's R54 pins (D-1: A) |
| T2 | M | T1 | M2,M3,M4 | Tests: e2e slot brief prints manifests sorted (C-17) |
| T3 | S | T2 | M2,M3,M4 | Sort KSB_MAN once after the scan in ksb_brief |
| T4 | M | T1 | M2,M3,M4 | Tests: ts-eval skips the construct call, still flags R6 (C-25) |
| T5 | S | T4 | M2,M3,M4 | Narrow ts-eval with one pattern-not (repo D-2: A) |
| T6 | M | T1 | M2,M3,M4 | Tests: adjacent-id redaction in status and morning reports (C-16) |
| T7 | M | T6 | M2,M3,M4 | lib/redact.sh, used by report_scrub and hw_write_report |
| T8 | M | T1 | M2,M3,M4 | Tests: HAWTHORNE_RUN and --disallowedTools in a segment (C-29) |
| T9 | S | T8 | M2,M3,M4 | hw_segment sets HAWTHORNE_RUN, disallows AskUserQuestion; CORE-RULES line |
| T10 | M | T1 | M2,M3,M4 | Tests: non-JSON settings warn and fail preflight; drop-ins (C-30) |
| T11 | M | T10 | M2,M3,M4 | Settings drop-ins, hw_settings_bad, dry-run warning, preflight checks |
| T12 | M | T1 | M2,M3,M4 | Tests: sandbox probe retry and never-downgrade, 32 combinations (C-14) |
| T13 | M | T12 | M2,M3,M4 | ki_sandbox_setting in the installer (+1 review round) |
| T14 | M | T1 | M2,M3,M4 | Tests: decision log Unblocked items and single Decided (K-1, K-2) |
| T15 | M | T14 | M2,M3,M4 | decisions.sh blocks_text and confirm rewrite |
| T16 | M | T1,T3,T5,T7,T9,T11,T13,T15 | M2,M3,M4 | Release 0.3.1: VERSION, CHANGELOG, MIGRATION, ADAPTER |

## DAG

```mermaid
graph TD
  T1[T1 release-files pins] --> T2[T2 tests C-17]
  T1 --> T4[T4 tests C-25]
  T1 --> T6[T6 tests C-16]
  T1 --> T8[T8 tests C-29]
  T1 --> T10[T10 tests C-30]
  T1 --> T12[T12 tests C-14]
  T1 --> T14[T14 tests K-1/K-2]
  T2 --> T3[T3 brief sort]
  T4 --> T5[T5 ts-eval]
  T6 --> T7[T7 redact]
  T8 --> T9[T9 launcher]
  T10 --> T11[T11 settings + preflight]
  T12 --> T13[T13 installer +1 review]
  T14 --> T15[T15 decisions.sh]
  T1 --> T16[T16 release]
  T3 --> T16
  T5 --> T16
  T7 --> T16
  T9 --> T16
  T11 --> T16
  T13 --> T16
  T15 --> T16
```
