# core-0.3.1: a fixes-only release

**Open decisions** (`/decide core-0.3.1` once they're filed; the brief files are in `briefs/`):
- **D-1** (blocks T1 and the release): approve the one edit to the locked `tests/test-release-files.sh` that relaxes
  its 0.3.0 pins (core-install D-8: A). Recommendation: A, edit in place.
- **D-2** (blocks T14, T15): add the two kit-status decision-log fixes (K-1, K-2) to 0.3.1. Recommendation: A, include
  them. Default if nobody decides: left out, and they go to 0.4.0 piece e.
- **D-3** (blocks every implementation task's verify): `tests/test-clean.sh` fails on main today, because repo D-2's
  answer (`docs/specs/decisions.md:24`) names a cloud library. Recommendation: A, reword that one line of your
  answer and commit it.

**Already decided:**
- repo **D-2**: A. Narrow `ts-eval` with one `pattern-not` for `new Function(this, $ID, {...})`, plus a test that
  `new Function('a','return a')` still fires.
- core-install **D-8**: A. The next release's spec relaxes `test-release-files.sh`'s 0.3.0 pins, as an edit the user
  approves. D-1 above is that approval.

## Context

**The problem.** 0.3.0 (2026-11-22) is the first release with the whole workflow in the core. The work kit's 0.3.0
adoption turned up six defects. Each one only tightens or fixes something, and none needs a new adapter key. The
plan is `~/kits/core-0.4.0-plan.md` (C-14, C-16, C-17, C-25, C-29, C-30, its "Releases: 0.3.1" list), checked by
`~/kits/core-0.4.0-audit/audit.md`. Neither file ships; this spec carries what the work needs.
- **C-17.** The e2e slot brief prints its manifests in `find` order, so a locked test passes on one filesystem and
  fails on another. Until that's fixed, no `sync-core.sh` shows `# fail 0` on the work machine.
- **C-14.** One failed sandbox probe makes the installer write `sandbox.failIfUnavailable: false`, even over a `true`
  the user already had.
- **C-16.** The status report misses the second of two adjacent 12-digit ids. Its error message names
  `.kit/verify.env` whatever the kit's config file is. The morning report gets no id redaction at all.
- **C-25.** `ts-eval` flags a construct call, `new Function(this, id, {...})`, which isn't dynamic code.
- **C-29.** A run's session can't tell it's in a run, and nothing stops its lead calling `AskUserQuestion`.
- **C-30.** The run's settings reader skips a settings file that isn't JSON without a word. Claude Code then ignores
  that file's deny and ask rules for the night. The reader also never reads `managed-settings.d/`.
- **Release.** `tests/test-release-files.sh` pins VERSION to exactly `0.3.0`. Without the D-1 edit, the 0.3.1 release
  fails its own `tests/run.sh`, and so does `sync-core.sh`, which runs it.
- **K-1 and K-2 (D-2).** These two came from this repo's own review notes, not the plan. `kit-status decision answer`
  writes "Unblocked: core, 0.3.1" (the `[blocks:]` text split on blanks). Confirming a Hawthorne answer adds a second
  `**Decided:**` and a second `**Unblocked:**` line (core-install D-8 shows both).

**Who uses it:**
- **Kit maintainers** (the user): sync 0.3.1 into each kit, and expect `# fail 0`.
- **Kits:** the web kit, the work kit, and the mocks under `tests/mocks/`.
- **Hawthorne runs**, and anyone reading a status or morning report someone forwarded.

**Why now.** The audit puts this release first. It's the smallest thing that gives the work kit a clean sync, and the
kit's switch commits wait on it (plan, "What each release unblocks").

**Sources, read 2026-11-23 against `32f12ad`:**
- `lib/slots/brief.sh:43-109`
- `lib/install/hooks.sh:108-120`
- `lib/install/settings.sh:60-71`
- `tools/kit-install.sh:158`
- `lib/status/report.sh:7-21,40`
- `lib/hawthorne/report.sh:307-323`
- `lib/stacks/js/rules.yml:13-20`
- `lib/hawthorne/session.sh:206-213`
- `lib/hawthorne/overlay.sh:9-51`
- `lib/hawthorne/run.sh:153-206`
- `lib/status/decisions.sh:21,113-129,166-169`
- `tests/test-release-files.sh`
- `tests/test-clean.sh:24-25`
- `claude --help` (`--disallowedTools <tools...>` is variadic)

## Requirements

### Release files (T1, D-1)

R1. WHEN `tests/test-release-files.sh` runs, THE test SHALL pass only if all of these hold:
- VERSION is `MAJOR.MINOR.PATCH`;
- CHANGELOG.md's first `## ` heading is `## <VERSION> (YYYY-MM-DD)`, with a real date;
- no `## Unreleased` heading is left.

  It SHALL fail when any one of them is broken.

R2. THE edit SHALL change only the test's R54 block and its header comment. Every other check, the vendored-copy check
included, stays as it is. It is the only edit to an existing test file in this release.

### e2e slot brief (C-17)

R3. [PROPERTY] WHEN the e2e slot brief lists manifests, THE brief SHALL print them in `LC_ALL=C` sorted order, in both
the one-line form and the "N manifests, e.g." form. For any order the manifests were created in, the brief's output
for one tree SHALL be byte-identical.

R4. The locked `tests/test-slot-brief-library-length.sh` SHALL pass unchanged.

### `ts-eval` (C-25, repo D-2)

R5. WHEN semgrep scans `new Function(this, <identifier>, { ... })`, which has exactly three arguments, the first
`this` and the last an object literal, THE `ts-eval` rule SHALL NOT flag it.

R6. THE `ts-eval` rule SHALL still flag each of these:
- `new Function('a', 'return a')`;
- `new Function(code)`;
- `new Function(this, id)`;
- `new Function(other, id, {...})`;
- `new Function(this, id, opts)`;
- `eval(x)`.

### Redaction (C-16)

R7. [PROPERTY] WHEN `kit-status --report` scrubs text, its output SHALL hold no run of exactly 12 digits bounded by
non-digits. That includes ids separated by one character (`<id> <id>`, `<id>,<id>`). The id rules SHALL be idempotent
(scrub of a scrubbed text changes nothing).

R8. IF `IDENTIFIER_PATTERNS` can't be applied to the status report, THEN the error SHALL name the kit's first
`REPO_CONFIG` file (`kc_config_name`), not a hard-coded `.kit/verify.env`.

R9. WHEN Hawthorne writes the morning report, THE report SHALL replace ARNs, 12-digit ids and `IDENTIFIER_PATTERNS`
matches with `[id]`, with R7's adjacency and idempotence. It SHALL leave links, paths, hosts, file names and every
step's command line byte-for-byte as before.

R10. IF `IDENTIFIER_PATTERNS` can't be applied to the morning report, THEN the report SHALL still be written, with the
built-in id rules applied and a first-section warning that names the kit's config file. A night's report is never
lost to a bad pattern.

### Run identity (C-29)

R11. WHEN Hawthorne starts a lead segment, THE launcher SHALL put `HAWTHORNE_RUN=<run id>` in the session's
environment, and SHALL pass `AskUserQuestion` as a disallowed tool, in a form that can't consume the prompt argument.

R12. THE "Unattended runs" section of `rules/CORE-RULES.md` SHALL say in one line that a session with `HAWTHORNE_RUN`
set is a run's. The section keeps its place after "Decision briefs" (`tests/test-steps-docs.sh` checks the order).

### Settings files (C-30)

R13. WHEN the dry run or the overlay reads the settings files, and one of them exists and isn't valid JSON, THE dry
run SHALL print a warning that names the file and says Claude Code will ignore its rules.

R14. WHEN `hawthorne preflight` runs and a settings file exists and isn't valid JSON, THE preflight SHALL FAIL with a
line that names the file. Moab's preflight, which calls it, fails with it.

R15. THE settings reader SHALL read `/etc/claude-code/managed-settings.d/*.json` after `managed-settings.json`, in
file-name order. R13 and R14 apply to each file. A test-only environment variable can **add** one more managed
directory, read after the real one. It never replaces or hides `/etc/claude-code`, and it is not an adapter key.

R16. An empty settings file stays skipped without a word, as in 0.3.0.

### Sandbox probe (C-14, +1 review)

R17. WHILE the installer decides `sandbox.failIfUnavailable` on Linux, THE probe SHALL be
`bwrap --ro-bind / / --dev /dev --proc /proc true`. It SHALL try up to three times, about a second apart, and answer
`true` on the first success.

R18. IF every try fails, AND the user's existing settings file (the one the installer merges into) has
`sandbox.failIfUnavailable: true` or can't be read or parsed, THEN THE installer SHALL write `true` and warn, unless
the environment has `KI_ALLOW_SANDBOX_FAIL_OPEN=1`. That variable is not an adapter key.

R19. IF every try fails and no existing setting says `true` (a fresh install, or the key absent), THEN THE installer
SHALL write `false` with 0.3.0's warning.

R20. `ki_sandbox_fail_closed <var>` SHALL keep its 0.3.0 contract, so the locked `tests/test-install-hooks.sh` (R25)
passes unchanged. The retry and the never-downgrade rule live in a new function that the installer calls.

R21. [PROPERTY] For any existing settings value (`true`, `false`, absent, unreadable) and any probe outcome
(success on try 1, 2 or 3, or never), the installer SHALL never write `false` where the existing value is `true` or
unknown, unless `KI_ALLOW_SANDBOX_FAIL_OPEN=1`.

### Decision log (K-1, K-2; only if D-2 is A)

R22. WHEN `kit-status decision answer` records an answer, THE `**Unblocked:**` line and the "Unblocked:" output SHALL
list the `[blocks:]` items as written, split on commas and semicolons and trimmed: `core 0.3.1`, not `core, 0.3.1`.
The tokens used to match task ids and other decisions SHALL stay as in 0.3.0, so nothing is blocked or unblocked
differently.

R23. WHEN the user confirms or changes a `decided-by-hawthorne` entry, THE entry SHALL keep one `**Decided:**` date on
its status line (the user's) and one `**Unblocked:**` line. The user's answer goes above Hawthorne's, and Hawthorne's
answer stays as history.

R24. Existing `decisions.md` files are not rewritten.

### Release (T16)

R25. VERSION SHALL be `0.3.1`. CHANGELOG.md SHALL open with `## 0.3.1 (<date>)`, and that entry SHALL call out each
behaviour change: C-14, C-16 and C-30 tighten, C-25 narrows a rule, C-29 changes the launcher, and K-1 and K-2 if D-2
is A.

R26. THE release SHALL add no adapter key and no `adapter.sh` function. `KA_KEYS` and `KA_FUNCTIONS` stay as in 0.3.0,
and the locked `tests/test-kit-info.sh` fixture comparison checks it. ADAPTER.md documents the two environment
variables (R15's test-only one by name only, and R18's) as environment, not keys.

R27. MIGRATION.md SHALL gain a short "0.3.0 to 0.3.1" section: nothing for a kit to change, the behaviour changes, and
the sync command. The locked `tests/test-migration.sh` passes unchanged.

R28. `tests/run.sh` SHALL print `# fail 0` in this repo. `tools/release-check.sh` SHALL print `release-check: PASS
0.3.1`, and that run includes the release's own `tests/run.sh` inside a scratch copy of `tests/mocks/web`.

### Every task

R29. Every new test file SHALL:
- be new, never an edit to a locked one;
- be mode 100755;
- be `shellcheck -x -S style` clean;
- run against both mocks where the code reads the adapter.

  It SHALL hold no literal run of twelve digits (`tests/test-clean.sh`): ids are built at run time.

R30. Nothing kit-specific (AGENTS.md):
- no kit, person, employer, host or cloud-provider name in code, comments, tests or CHANGELOG;
- C-25's rule comment describes the construct shape and doesn't name the library it comes from.

## What changes, and what must not

**Changes:**
- `lib/slots/brief.sh`;
- `lib/stacks/js/rules.yml`;
- `lib/status/report.sh`, and `lib/status/decisions.sh` (D-2 only);
- a new `lib/redact.sh`, holding the shared id rules;
- `lib/hawthorne/report.sh`, `session.sh`, `overlay.sh` and `run.sh` (preflight);
- `lib/install/hooks.sh`, `lib/install/settings.sh` if the merge needs it, and `tools/kit-install.sh` (one call site);
- `rules/CORE-RULES.md` (one line);
- `tests/test-release-files.sh` (D-1 only);
- new test files;
- `VERSION`, `CHANGELOG.md`, `MIGRATION.md`, `ADAPTER.md`.

**Must not change:**
- `lib/adapter.sh` `KA_KEYS` and `KA_FUNCTIONS`;
- the kit hooks (`hooks/kit-*.sh`, `hooks/kit-hooks.json`), `lib/kit-rules.sh` and `lib/kit-common.sh`;
- `lib/hawthorne/policy.sh`, and the run's forbidden list;
- the `agent-verify` driver;
- `lib/moab/`;
- any locked test file other than `tests/test-release-files.sh`;
- the mocks, other than additions.

## Out of scope

- Everything else in the 0.4.0 plan, C-1 to C-13, C-15, C-18 to C-24 and C-26 to C-47, which goes in 0.4.0 and later
  (the audit's cuts). That includes C-9's fold (repo D-3) and C-19's decide floor.
- repo D-1 (`- Stack:` bullets for `moab prep`). It's a feature, and 0.3.1 is fixes only, so it goes in 0.4.0 or later.
- F-9 (`PROTECTED_TESTS` replaces the built-in globs instead of adding to them). It's a note for the core owner, with no
  change here.
- Syncing 0.3.1 into the web kit or the work kit, and tagging or publishing it. Those are the user's (AGENTS.md).
- Rewriting existing decision logs that already carry K-1's or K-2's damage.

## Milestones

No dates have been given yet, so every target is `none` until the user names one.

| id | milestone | target |
|---|---|---|
| M1 | Spec approved, and D-1 and D-2 answered | none |
| M2 | Every task merged to main, the installer's extra review round included; `tests/run.sh` `# fail 0` | none |
| M3 | `tools/release-check.sh` PASS 0.3.1, and the user has built the tarball with `tools/make-release.sh` | none |
| M4 | The user has synced 0.3.1 into the work kit, and `sync-core.sh` shows `# fail 0` | none |
